import Combine
import Foundation

/// Anonymous app use, for the owner's page on halopro.xyz/scout (as in Jeroboam): how many people
/// open Scout each day, how long they stay, which tabs they use, and how many stories, briefings,
/// stocks and recordings they open or play. Kept per day on the phone and sent when Scout goes to
/// the background, with a random install number only (made by the app, never linked to a person or
/// an Apple account; no location, no device details). App Privacy: Product Interaction and Other
/// Usage Data, not linked to the user, no tracking.
@MainActor
final class Usage {
    static let shared = Usage()

    private struct Day: Codable {
        var seconds: Double = 0
        var sessions = 0
        var tabs: [String: Double] = [:]
        var events: [String: Int] = [:]
        var listened: Double = 0
        var visits: [[Int]] = []          // each opening: [minutes after midnight, seconds it stayed open]
    }

    private static let tabNames = ["today", "briefings", "stocks", "history"]
    private var activeSince: Date?
    private var tab = 0
    private var tabSince = Date()
    private var listenSince: Date?
    private var watching: AnyCancellable?

    /// The random install number (made once; deleting the app forgets it).
    private static var device: String {
        let d = UserDefaults.standard
        if let id = d.string(forKey: "usage.device") { return id }
        let id = UUID().uuidString
        d.set(id, forKey: "usage.device")
        return id
    }

    private static func dayKey(_ date: Date = .now) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }
    private func load(_ day: String) -> Day {
        UserDefaults.standard.data(forKey: "usage." + day).flatMap { try? JSONDecoder().decode(Day.self, from: $0) } ?? Day()
    }
    private func store(_ d: Day, _ day: String) {
        if let data = try? JSONEncoder().encode(d) { UserDefaults.standard.set(data, forKey: "usage." + day) }
    }
    private func change(_ f: (inout Day) -> Void) {
        let k = Self.dayKey()
        var d = load(k)
        f(&d)
        store(d, k)
    }

    // MARK: What's counted

    /// Something done: "story", "briefing:Tech", "audio:story", "stock", "link:news", "offer"…
    /// Safe from anywhere: the count is made on the main thread.
    nonisolated static func count(_ event: String) {
        let e = String(event.prefix(40))
        Task { @MainActor in shared.change { $0.events[e, default: 0] += 1 } }
    }

    // MARK: Time in the app

    func becameActive() {
        activeSince = .now
        tabSince = .now
        let c = Calendar.current.dateComponents([.hour, .minute], from: .now)
        change { d in
            d.sessions += 1
            if d.visits.count < 60 { d.visits.append([(c.hour ?? 0) * 60 + (c.minute ?? 0), 0]) }
        }
        watchListening()
    }

    func tabChanged(_ t: Int) {
        closeTab()
        tab = t
    }

    private func closeTab() {
        let s = Date().timeIntervalSince(tabSince)
        tabSince = .now
        guard activeSince != nil, s > 0, s < 6 * 3600 else { return }
        let name = Self.tabNames[min(max(tab, 0), 3)]
        change { $0.tabs[name, default: 0] += s }
    }

    func wentAway() {
        closeTab()
        if let a = activeSince {
            let s = Date().timeIntervalSince(a)
            if s > 0, s < 6 * 3600 {
                change { d in
                    d.seconds += s
                    if !d.visits.isEmpty { d.visits[d.visits.count - 1][1] += Int(s) }
                }
            }
        }
        activeSince = nil
        closeListening(keepGoing: Speaker.shared.now != nil && !Speaker.shared.paused)
        send()
    }

    // MARK: Time listening (the briefings and stories read aloud, in the app or with the phone locked)

    private func watchListening() {
        guard watching == nil else { return }
        let speaker = Speaker.shared
        watching = speaker.$now.combineLatest(speaker.$paused)
            .map { now, paused in now != nil && !paused }
            .removeDuplicates()
            .sink { [weak self] on in
                guard let self else { return }
                if on { self.listenSince = .now } else { self.closeListening(keepGoing: false) }
            }
    }

    private func closeListening(keepGoing: Bool) {
        if let since = listenSince {
            let s = Date().timeIntervalSince(since)
            if s > 0, s < 6 * 3600 { change { $0.listened += s } }
        }
        listenSince = keepGoing ? .now : nil
    }

    // MARK: Sending

    /// Today's totals (and the last day not sent yet), replacing what the service had for that day.
    private func send() {
        guard let base = StocksRequests.url else { return }
        let d = UserDefaults.standard
        let today = Self.dayKey()
        var days = [today]
        if let last = d.string(forKey: "usage.sentDay"), last != today { days.insert(last, at: 0) }
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        for day in days {
            let u = load(day)
            guard u.seconds > 0 || !u.events.isEmpty || u.listened > 0 else { continue }
            let body: [String: Any] = [
                "day": day, "seconds": Int(u.seconds), "sessions": u.sessions, "listened": Int(u.listened),
                "tabs": u.tabs.mapValues { Int($0) }, "events": u.events,
                "visits": u.visits.map { [String(format: "%02d:%02d", ($0.first ?? 0) / 60, ($0.first ?? 0) % 60), $0.count > 1 ? $0[1] : 0] },
                "version": version, "plus": Plus.isActive, "tf": Plus.isTestFlight,
                // Apple's test system (TestFlight, App Review): its purchases are free, so the owner's
                // page doesn't count them as subscribers. Read in every build, the App Store one included.
                "sandbox": Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt",
            ]
            var req = URLRequest(url: base.appending(path: "usage"))
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue(Self.device, forHTTPHeaderField: "x-scout-device")
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
            req.timeoutInterval = 15
            Task.detached { _ = try? await URLSession.shared.data(for: req) }
        }
        d.set(today, forKey: "usage.sentDay")
        // a week is kept on the phone
        if let old = Calendar.current.date(byAdding: .day, value: -8, to: .now) { d.removeObject(forKey: "usage." + Self.dayKey(old)) }
    }
}
