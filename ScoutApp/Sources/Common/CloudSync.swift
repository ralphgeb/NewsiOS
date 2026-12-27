import SwiftUI
import UIKit

/// iCloud sync, as in Jeroboam: no account and no sign-in. Everything follows the iCloud account the
/// phone is signed in to, through iCloud's key-value store (small and quick, up to 1 MB in all):
/// your profile (name and picture), every setting (topics, places, look, language, Today's cards,
/// stocks you follow, …), History and Saved. A new phone or a reinstall gets it all back within seconds.
///
/// History and Saved merge story by story, so neither phone loses anything; a story removed from Saved
/// (or History cleared) on one phone goes on the others too. Settings and the profile: the latest change wins.
@MainActor
final class CloudSync: ObservableObject {
    static let shared = CloudSync()

    /// Settings › iCloud. On by default; turning it on fetches what iCloud has, then sends this phone's.
    @Published var enabled: Bool = (UserDefaults.standard.object(forKey: "icloud.sync") as? Bool) ?? true {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "icloud.sync")
            if enabled && !oldValue { restore() }
        }
    }
    @Published private(set) var lastSync: Date? = UserDefaults.standard.object(forKey: "icloud.lastSync") as? Date
    @Published private(set) var restoring = false
    /// The phone is signed in to iCloud (otherwise nothing can sync, whatever the switch says).
    var available: Bool { FileManager.default.ubiquityIdentityToken != nil }

    private let kv = NSUbiquitousKeyValueStore.default
    private weak var store: NewsStore?
    private var pushWork: DispatchWorkItem?
    private var merging = false

    /// The settings that travel with you (in UserDefaults or the App Group, wherever the app keeps each).
    /// Not here: Scout Plus (the App Store's to restore), what's playing, notification bookkeeping.
    static let settingKeys = [
        "news.interests", "news.regions", "news.section", "onboarded", "scout.language", "appearance.v2",
        "plus.freeStyle", "notify.morning", "listen.visual", "playall.sections", "transit.city", "week.startsOnMonday",
        "stocks.mine", "weather.mode", "weather.compact", "weather.showRain", "tube.compact", "glance.open",
        "today.cards.v4", "today.hidden",
    ]

    func start(_ store: NewsStore) {
        self.store = store
        NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: kv, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.pull() }
        }
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.settingsMaybeChanged() }
        }
        lastSettings = Self.settingsSnapshot()
        restore()
    }

    /// Fetch what iCloud has first (it can take a few seconds on a new phone), send this phone's only afterwards.
    func restore() {
        guard enabled else { return }
        restoring = true
        kv.synchronize()
        pull()
        for delay in [1.5, 4.0, 8.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.kv.synchronize(); self?.pull() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            self?.pull(); self?.restoring = false; self?.pushAll()
        }
    }

    /// Settings › Sync now.
    func syncNow() { kv.synchronize(); pull(); pushAll() }

    /// Delete my data: everything Scout keeps about you, on this phone and in iCloud. Scout Plus stays
    /// with your Apple account, and the app's language stays as it is. The welcome shows again.
    func deleteEverything() {
        pushWork?.cancel()
        merging = true
        for key in kv.dictionaryRepresentation.keys { kv.removeObject(forKey: key) }
        kv.synchronize()
        store?.eraseAll()
        Profile.shared.erase()
        let keep = AppLanguage.current
        for key in Self.settingKeys + ["icloud.settingsAt", "icloud.lastSync", "profile.at", "icloud.historyClearedAt", "icloud.unsaved"] {
            UserDefaults.standard.removeObject(forKey: key)
            Shared.defaults.removeObject(forKey: key)
        }
        // the anonymous usage counts start again under a new random id
        for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix("usage.") {
            UserDefaults.standard.removeObject(forKey: key)
        }
        AppLanguage.set(keep)
        lastSync = nil
        merging = false
        Shared.defaults.set(false, forKey: "onboarded")
        UserDefaults.standard.set(false, forKey: "onboarded")
    }

    /// History, Saved or the profile changed on this phone.
    func changed() { schedulePush() }

    private var lastSettings: [String: Data] = [:]
    private func settingsMaybeChanged() {
        guard !merging else { return }
        let now = Self.settingsSnapshot()
        if now != lastSettings {
            lastSettings = now
            UserDefaults.standard.set(Date(), forKey: "icloud.settingsAt")
            schedulePush()
        }
    }

    private func schedulePush() {
        guard enabled, !merging, !restoring else { return }
        pushWork?.cancel()
        let w = DispatchWorkItem { [weak self] in Task { @MainActor in self?.pushAll() } }
        pushWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: w)
    }

    // MARK: Send

    private func pushAll() {
        guard enabled, let store else { return }
        // settings: each value as property-list data, with the time of the last change here
        let settingsAt = UserDefaults.standard.object(forKey: "icloud.settingsAt") as? Date ?? .distantPast
        let remoteAt = kv.object(forKey: "settingsAt") as? Date ?? .distantPast
        if settingsAt > remoteAt {
            kv.set(Self.settingsSnapshot(), forKey: "settings")
            kv.set(settingsAt, forKey: "settingsAt")
        }
        // History (the latest 200) and Saved, made small: no Arabic copy, three sources at most, compressed
        if let h = Self.pack(store.history.prefix(200).map { HistoryEntry(story: Self.slim($0.story), opened: $0.opened) }) { kv.set(h, forKey: "history") }
        if let s = Self.pack(store.saved.map(Self.slim)) { kv.set(s, forKey: "saved") }
        kv.set(Self.encodeDates(Self.unsaved), forKey: "unsaved")
        if let cleared = Self.historyClearedAt { kv.set(cleared, forKey: "historyClearedAt") }
        Profile.shared.push(to: kv)
        kv.synchronize()
        markSynced()
    }

    // MARK: Fetch

    private func pull() {
        guard enabled, let store else { return }
        merging = true
        defer { merging = false; lastSettings = Self.settingsSnapshot() }
        // settings: iCloud's when they're newer than this phone's
        let localAt = UserDefaults.standard.object(forKey: "icloud.settingsAt") as? Date ?? .distantPast
        if let remoteAt = kv.object(forKey: "settingsAt") as? Date, remoteAt > localAt,
           let settings = kv.dictionary(forKey: "settings") as? [String: Data] {
            for (key, data) in settings {
                guard let value = try? PropertyListSerialization.propertyList(from: data, format: nil) else { continue }
                // whichever store the app reads it from (writing both is harmless)
                UserDefaults.standard.set(value, forKey: key)
                Shared.defaults.set(value, forKey: key)
            }
            UserDefaults.standard.set(remoteAt, forKey: "icloud.settingsAt")
            if let lang = settings["scout.language"].flatMap({ try? PropertyListSerialization.propertyList(from: $0, format: nil) as? String }).flatMap(AppLanguage.init) {
                if lang.rawValue != LanguageState.shared.code { ScoutApp.flipUIKit(lang); AppLanguage.set(lang) }
            }
        }
        // removals and clears from the other phones
        let remoteUnsaved = Self.decodeDates(kv.dictionary(forKey: "unsaved"))
        Self.unsaved.merge(remoteUnsaved) { max($0, $1) }
        if let cleared = kv.object(forKey: "historyClearedAt") as? Date, cleared > (Self.historyClearedAt ?? .distantPast) {
            Self.historyClearedAt = cleared
        }
        let history: [HistoryEntry] = kv.data(forKey: "history").flatMap(Self.unpack) ?? []
        let saved: [Story] = kv.data(forKey: "saved").flatMap(Self.unpack) ?? []
        store.mergeFromCloud(history: history, saved: saved, unsaved: Self.unsaved, historyClearedAt: Self.historyClearedAt)
        Profile.shared.pull(from: kv)
        if kv.object(forKey: "settingsAt") != nil || !history.isEmpty || !saved.isEmpty { markSynced() }
    }

    private func markSynced() {
        lastSync = Date()
        UserDefaults.standard.set(lastSync, forKey: "icloud.lastSync")
    }

    // MARK: Removals

    /// Stories taken out of Saved, and when (so the other phones don't bring them back).
    static var unsaved: [String: Date] {
        get { decodeDates(UserDefaults.standard.dictionary(forKey: "icloud.unsaved")) }
        set {
            // a month is plenty for every phone to hear about it
            let recent = newValue.filter { $0.value > Date.now.addingTimeInterval(-30 * 86400) }
            UserDefaults.standard.set(encodeDates(recent), forKey: "icloud.unsaved")
        }
    }
    static var historyClearedAt: Date? {
        get { UserDefaults.standard.object(forKey: "icloud.historyClearedAt") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "icloud.historyClearedAt") }
    }

    // MARK: Helpers

    static func settingsSnapshot() -> [String: Data] {
        var out: [String: Data] = [:]
        for key in settingKeys {
            guard let value = UserDefaults.standard.object(forKey: key) ?? Shared.defaults.object(forKey: key) else { continue }
            if let data = try? PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0) { out[key] = data }
        }
        return out
    }

    private static func slim(_ s: Story) -> Story {
        var s = s
        s.ar = nil
        if let src = s.sources, src.count > 3 { s.sources = Array(src.prefix(3)) }
        return s
    }

    private static func pack<T: Encodable>(_ value: T) -> Data? {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        e.dateEncodingStrategy = .iso8601
        guard let raw = try? e.encode(value) else { return nil }
        return try? (raw as NSData).compressed(using: .lzfse) as Data
    }

    private static func unpack<T: Decodable>(_ data: Data) -> T? {
        guard let raw = try? (data as NSData).decompressed(using: .lzfse) as Data else { return nil }
        return try? Feed.decoder.decode(T.self, from: raw)
    }

    private static func encodeDates(_ d: [String: Date]) -> [String: Double] { d.mapValues(\.timeIntervalSince1970) }
    private static func decodeDates(_ d: [String: Any]?) -> [String: Date] {
        (d ?? [:]).compactMapValues { ($0 as? Double).map(Date.init(timeIntervalSince1970:)) }
    }
}

/// Your name and picture, kept on this phone and in iCloud. Shown at the top of Settings.
@MainActor
final class Profile: ObservableObject {
    static let shared = Profile()

    @Published var name: String = UserDefaults.standard.string(forKey: "profile.name") ?? "" {
        didSet { guard name != oldValue else { return }; UserDefaults.standard.set(name, forKey: "profile.name"); touch() }
    }
    @Published private(set) var photo: UIImage? = Profile.loadPhoto()

    var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        return parts.compactMap(\.first).map(String.init).joined().uppercased()
    }

    /// Delete my data: no name, no picture (iCloud's copy is cleared by CloudSync).
    func erase() {
        name = ""
        photo = nil
        try? FileManager.default.removeItem(at: Self.photoURL)
        UserDefaults.standard.removeObject(forKey: "profile.name")
    }

    func setPhoto(_ image: UIImage?) {
        photo = image.map { Self.square($0) }
        if let photo, let data = photo.jpegData(compressionQuality: 0.8) {
            try? data.write(to: Self.photoURL, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: Self.photoURL)
        }
        touch()
    }

    private func touch() {
        UserDefaults.standard.set(Date(), forKey: "profile.at")
        CloudSync.shared.changed()
    }

    func push(to kv: NSUbiquitousKeyValueStore) {
        let at = UserDefaults.standard.object(forKey: "profile.at") as? Date ?? .distantPast
        guard at > (kv.object(forKey: "profileAt") as? Date ?? .distantPast) else { return }
        kv.set(name, forKey: "profileName")
        // a small copy of the picture (iCloud's key-value store is for small things)
        if let photo, let small = Self.square(photo, side: 240).jpegData(compressionQuality: 0.7) {
            kv.set(small, forKey: "profilePhoto")
        } else {
            kv.removeObject(forKey: "profilePhoto")
        }
        kv.set(at, forKey: "profileAt")
    }

    func pull(from kv: NSUbiquitousKeyValueStore) {
        guard let remoteAt = kv.object(forKey: "profileAt") as? Date,
              remoteAt > (UserDefaults.standard.object(forKey: "profile.at") as? Date ?? .distantPast) else { return }
        let remoteName = kv.string(forKey: "profileName") ?? ""
        if remoteName != name { name = remoteName }
        if let data = kv.data(forKey: "profilePhoto"), let img = UIImage(data: data) {
            photo = img
            try? data.write(to: Self.photoURL, options: .atomic)
        } else if kv.data(forKey: "profilePhoto") == nil {
            photo = nil
            try? FileManager.default.removeItem(at: Self.photoURL)
        }
        UserDefaults.standard.set(remoteAt, forKey: "profile.at")
    }

    private static var photoURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appending(path: "profile.jpg")
    }

    private static func loadPhoto() -> UIImage? {
        (try? Data(contentsOf: photoURL)).flatMap(UIImage.init(data:))
    }

    /// The middle square of a picture, at most `side` points.
    static func square(_ image: UIImage, side: CGFloat = 600) -> UIImage {
        let s = min(image.size.width, image.size.height)
        let out = min(side, s)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: out, height: out), format: format).image { _ in
            let scale = out / s
            let w = image.size.width * scale, h = image.size.height * scale
            image.draw(in: CGRect(x: (out - w) / 2, y: (out - h) / 2, width: w, height: h))
        }
    }
}
