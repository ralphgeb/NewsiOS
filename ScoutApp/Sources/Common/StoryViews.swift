import SwiftUI
import UIKit

/// Opens a story, with the list it was opened from so you can swipe to the next one.
struct StoryRoute: Hashable {
    let id: String
    var sequence: [String] = []
}

/// A company's page: its live price, chart, AI summary and every story that names it.
struct TickerRoute: Hashable {
    let ticker: String
    let name: String?
}

private struct StoryNamespaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

extension EnvironmentValues {
    /// Where a tab's story cards and the story page meet, so a card grows into its story.
    var storyNamespace: Namespace.ID? {
        get { self[StoryNamespaceKey.self] }
        set { self[StoryNamespaceKey.self] = newValue }
    }
}

extension View {
    /// Gives a tab its own space for cards growing into their stories.
    func storyZoomScope() -> some View { modifier(StoryZoomScope()) }

    /// Marks a card as the one its story grows out of (iOS 18 and later).
    func storyZoomSource(_ id: String?) -> some View { modifier(StoryZoomSource(id: id)) }
}

private struct StoryZoomScope: ViewModifier {
    @Namespace private var ns
    func body(content: Content) -> some View { content.environment(\.storyNamespace, ns) }
}

private struct StoryZoomSource: ViewModifier {
    @Environment(\.storyNamespace) private var ns
    let id: String?

    func body(content: Content) -> some View {
        if #available(iOS 18, *), let ns, let id {
            content.matchedTransitionSource(id: id, in: ns) { $0.clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)) }
        } else {
            content
        }
    }
}

/// The story page, growing out of the card that was tapped.
private struct StoryZoomDestination: View {
    @Environment(\.storyNamespace) private var ns
    let route: StoryRoute

    var body: some View {
        if #available(iOS 18, *), let ns {
            StoryPager(route: route).navigationTransition(.zoom(sourceID: route.id, in: ns))
        } else {
            StoryPager(route: route)
        }
    }
}

extension View {
    /// The pages every tab can push: a story, and a company.
    func storyDestinations() -> some View {
        self
            .navigationDestination(for: StoryRoute.self) { StoryZoomDestination(route: $0) }
            .navigationDestination(for: TickerRoute.self) { StockDetailView(route: $0) }
    }
}

extension Format {
    /// The News page's line: "Your morning briefing", or which day's it is when it's older.
    static func briefing(_ date: Date) -> String {
        let cal = Calendar.current
        let h = cal.component(.hour, from: date)
        let part = h < 12 ? "morning" : h < 17 ? "afternoon" : "evening"
        if cal.isDateInToday(date) { return L("Your \(part) briefing") }
        if cal.isDateInYesterday(date) { return L("Yesterday's \(part) briefing") }
        return F("Your briefing from %@", date.formatted(.dateTime.weekday(.wide).locale(AppLanguage.current.locale)))
    }

    /// "Just now", "12m ago", "3h ago", "Yesterday", "4d ago"
    static func ago(_ date: Date?) -> String {
        guard let date, date != .distantPast else { return "" }
        let s = Date.now.timeIntervalSince(date)
        if s < 60 { return L("Just now") }
        if s < 3600 { return F("%dm ago", Int(s / 60)) }
        if s < 86400 { return F("%dh ago", Int(s / 3600)) }
        let d = Int(s / 86400)
        return d == 1 ? L("Yesterday") : F("%dd ago", d)
    }
}

// MARK: - Images

/// Pictures for stories, kept in memory while the app runs and on disk through URLCache.
final class ImageLoader {
    static let shared = ImageLoader()
    private let memory = NSCache<NSURL, UIImage>()
    private let session: URLSession

    private init() {
        memory.countLimit = 300
        // decoded pictures, in bytes: room for every briefing's cover and the first stories of each
        memory.totalCostLimit = 220 << 20
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(memoryCapacity: 30 << 20, diskCapacity: 300 << 20)
        config.requestCachePolicy = .returnCacheDataElseLoad
        // some news sites refuse requests that don't look like a browser
        config.httpAdditionalHeaders = ["User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"]
        session = URLSession(configuration: config)
    }

    func cached(_ url: URL) -> UIImage? { memory.object(forKey: url as NSURL) }

    /// Downloads pictures ahead of time into the disk cache (a few at a time, quietly, not in Low
    /// Data Mode), so a story opened later shows its picture straight away.
    private let warmSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.allowsConstrainedNetworkAccess = false
        config.urlCache = nil
        config.httpMaximumConnectionsPerHost = 2
        return URLSession(configuration: config)
    }()
    private let warmLock = NSLock()
    private var warmed = Set<URL>()

    func warm(_ urls: [URL]) {
        warmLock.lock()
        let todo = urls.filter { warmed.insert($0).inserted }
        warmLock.unlock()
        guard !todo.isEmpty, let cache = session.configuration.urlCache else { return }
        let headers = session.configuration.httpAdditionalHeaders as? [String: String]
        let quiet = warmSession
        Task.detached(priority: .utility) {
            // four at a time
            for start in stride(from: 0, to: todo.count, by: 4) {
                await withTaskGroup(of: Void.self) { group in
                    for url in todo[start..<min(todo.count, start + 4)] {
                        group.addTask {
                            let request = URLRequest(url: url)
                            if cache.cachedResponse(for: request) != nil { return }
                            var req = request
                            req.allHTTPHeaderFields = headers
                            guard let result = try? await quiet.data(for: req),
                                  let http = result.1 as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return }
                            cache.storeCachedResponse(CachedURLResponse(response: result.1, data: result.0), for: request)
                        }
                    }
                }
            }
        }
    }

    /// Gets pictures ready in memory, in the order given, four at a time, so they show on the
    /// first frame (briefing covers, the top of each list, the next stories in a swipe).
    @discardableResult
    func prepare(_ urls: [URL], priority: TaskPriority = .utility) -> Task<Void, Never>? {
        var seen = Set<URL>()
        let todo = urls.filter { cached($0) == nil && seen.insert($0).inserted }
        guard !todo.isEmpty else { return nil }
        return Task.detached(priority: priority) {
            for start in stride(from: 0, to: todo.count, by: 4) {
                await withTaskGroup(of: Void.self) { group in
                    for url in todo[start..<min(todo.count, start + 4)] {
                        group.addTask { _ = await self.image(url) }
                    }
                }
            }
        }
    }

    func image(_ url: URL) async -> UIImage? {
        if let img = cached(url) { return img }
        guard let result = try? await session.data(from: url),
              (result.1 as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true,
              let img = UIImage(data: result.0) else { return nil }
        // shrink big pictures once, so scrolling stays smooth
        let ready = img.preparingThumbnail(of: Self.fit(img.size, max: 1200)) ?? img
        let px = ready.size.width * ready.scale * ready.size.height * ready.scale
        memory.setObject(ready, forKey: url as NSURL, cost: Int(px * 4))
        return ready
    }

    private static func fit(_ size: CGSize, max m: CGFloat) -> CGSize {
        let scale = min(1, m / max(size.width, size.height, 1))
        return CGSize(width: size.width * scale, height: size.height * scale)
    }
}

struct RemoteImage<Placeholder: View>: View {
    let url: URL?
    @ViewBuilder var placeholder: () -> Placeholder
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            // a picture already in memory shows on the very first frame, with no placeholder flash
            if let shown = image ?? url.flatMap({ ImageLoader.shared.cached($0) }) {
                Image(uiImage: shown).resizable().scaledToFill()
                    .transition(.opacity)
            } else {
                placeholder()
            }
        }
        .task(id: url) {
            guard let url else { image = nil; return }
            if let hit = ImageLoader.shared.cached(url) { image = hit; return }
            let loaded = await ImageLoader.shared.image(url)
            withAnimation(.easeOut(duration: 0.2)) { image = loaded }
        }
    }
}

/// A story's picture, or a quiet box with the outlet's name when it has none.
struct StoryImage: View {
    let story: Story?
    /// A picture chosen for this place (a briefing's own), used instead of the story's.
    var url: URL? = nil

    var body: some View {
        Color.clear
            .overlay {
                RemoteImage(url: url ?? story?.imageURL) {
                    // loading or no picture: Scout's mark, embossed in white
                    ScoutPlaceholder()
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}

// MARK: - Small pieces

/// The outlet's icon and name, with how many more are covering it.
struct SourceLine: View {
    let story: Story

    var body: some View {
        HStack(spacing: 5) {
            Favicon(host: story.lead?.host)
            Text(L(story.outletName))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.text.opacity(0.75))
                .lineLimit(1)
            if story.outletCount > 1 {
                Text("+\(story.outletCount - 1)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.tertiary)
            }
        }
    }
}

struct Favicon: View {
    let host: String?
    var size: CGFloat = 14

    var body: some View {
        RemoteImage(url: host.flatMap { URL(string: "https://www.google.com/s2/favicons?domain=\($0)&sz=64") }) {
            Circle().fill(Theme.track)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
    }
}

/// Companies a story could move: an arrow (ink for up, accent for down) and the ticker.
struct TickerChips: View {
    let story: Story
    var limit = 3
    /// On a row's tinted companies band: the chips take the card's colour so they stand out on it.
    var onBand = false

    var body: some View {
        let list = Array((story.stocks ?? []).prefix(limit))
        if !list.isEmpty {
            HStack(spacing: 5) {
                ForEach(list, id: \.ticker) { k in
                    HStack(spacing: 3) {
                        Image(systemName: Direction.arrow(k.direction)).font(.system(size: 8, weight: .bold))
                            .foregroundStyle(k.direction == "down" ? Theme.accent : Theme.ink)
                        Text(L(k.ticker)).font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Theme.text.opacity(0.75))
                    }
                    .padding(.horizontal, 6)
                    .frame(height: 20)
                    .background(onBand ? Theme.card : Theme.track, in: Capsule())
                }
            }
        }
    }
}

/// A section title: big and heavy like the page titles, in the accent, with an optional count.
struct SectionHead: View {
    let title: String
    var detail: String? = nil
    /// A line under the title, on the left ("US, by market value").
    var subtitle: String? = nil
    /// Space above the title.
    var top: CGFloat = 14

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(L(title))
                    .font(Theme.title(26, weight: .heavy))
                    .tracking(Theme.tracking(-0.5))
                    .foregroundStyle(Theme.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer()
                if let detail {
                    Text(L(detail)).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.tertiary)
                }
            }
            if let subtitle {
                Text(L(subtitle)).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.secondary)
            }
        }
        .padding(.horizontal, 2)
        .padding(.top, top)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Cards and rows

/// A big picture over the headline and summary.
struct HeroCard: View {
    let story: Story

    var body: some View {
        BigTile(story: story, title: story.title, text: story.summary, height: Design.heroImage)
    }
}

/// A row's picture: square on the left, where it faces the text, and rounded on the right like
/// the card it sits in; on a taller row (one with companies under it) only its top right is
/// rounded.
struct RowPictureShape: Shape {
    var tall = false
    var radius: CGFloat = 16

    func path(in rect: CGRect) -> Path {
        UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0,
                               bottomTrailingRadius: tall ? 0 : radius, topTrailingRadius: radius,
                               style: .continuous).path(in: rect)
    }
}

/// Headline on the left, picture on the right.
struct StoryRow: View {
    let story: Story
    var number: Int? = nil
    var text: String? = nil

    private var hasStocks: Bool { !(story.stocks ?? []).isEmpty }

    var body: some View {
        if hasStocks {
            // the companies get a tinted band under the row; the picture stands on it, so its
            // square bottom corners meet the band rather than the text
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 12) {
                    words.padding(.bottom, 12)
                    Spacer(minLength: 0)
                    StoryImage(story: story)
                        .frame(width: Design.thumbnail)
                        .frame(minHeight: Design.thumbnail, maxHeight: .infinity)
                        .clipShape(RowPictureShape(tall: true))
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.top, 14)
                // the band runs from where the text starts to the picture's right edge: square on top,
                // where the picture stands on it, rounded underneath, so picture and band read as one piece
                HStack(spacing: 0) {
                    TickerChips(story: story, limit: 4, onBand: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(Theme.track.opacity(0.45),
                            in: UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 16, bottomTrailingRadius: 16,
                                                       topTrailingRadius: 0, style: .continuous))
                .padding(.leading, number == nil ? 16 : 50)
                .padding(.trailing, 16)
                .padding(.bottom, 14)
            }
            .contentShape(Rectangle())
        } else {
            HStack(alignment: .top, spacing: 12) {
                words
                Spacer(minLength: 0)
                StoryImage(story: story)
                    .frame(width: Design.thumbnail, height: Design.thumbnail)
                    .clipShape(RowPictureShape())
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
    }

    private var words: some View {
        HStack(alignment: .top, spacing: 12) {
            if let number {
                Text("\(number)").font(Theme.number(20, weight: .bold)).foregroundStyle(Theme.tertiary)
                    .frame(width: 22, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 6) {
                SourceLine(story: story)
                Text(L(story.title))
                    .font(Theme.headline(16.5))
                    .foregroundStyle(Theme.text)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
                if let text, !text.isEmpty {
                    Text(L(text)).font(.system(size: 13)).foregroundStyle(Theme.secondary).lineLimit(3)
                }
                Text(L(Format.ago(story.published))).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.tertiary)
            }
        }
    }
}

/// Rows on one card, with hairlines between them, like Halo's grouped metrics.
struct StoryList: View {
    let stories: [Story]
    let sequence: [String]
    /// Under the paywall preview: one veil and one lock for the whole card.
    var locked = false

    // the rows stay Scout's own in every layout: the headline beside a picture
    var body: some View { classic }

    private var classic: some View {
        VStack(spacing: 0) {
            ForEach(stories) { s in
                NavigationLink(value: StoryRoute(id: s.id, sequence: sequence)) { StoryRow(story: s) }
                    .buttonStyle(PressStyle())
                    .storyZoomSource(s.id)
                if s.id != stories.last?.id {
                    Rectangle().fill(Theme.hairline).frame(height: 0.5).padding(.leading, 16)
                }
            }
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .locked(locked)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// A gentle press: the card dims and shrinks a touch.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

/// The round minus or plus on a card's corner in edit mode (from Halo).
struct CornerButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.background)
                .frame(width: 26, height: 26)
                .background(symbol == "minus" ? Theme.ink : Theme.accent, in: Circle())
                .overlay(Circle().stroke(Theme.background, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// A friendly empty state.
struct EmptyCard: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 26, weight: .light)).foregroundStyle(Theme.tertiary)
            Text(L(title)).font(Theme.headline(18)).foregroundStyle(Theme.text)
            Text(L(text)).font(.system(size: 14)).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
        }
        .padding(.vertical, 36)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// The capsule switcher used for News sections and rumour states: a filled capsule slides to the
/// one you pick.
struct CapsuleSwitcher<Item: Hashable & Identifiable>: View {
    let items: [Item]
    @Binding var selection: Item
    let title: (Item) -> String
    var badge: (Item) -> Int = { _ in 0 }
    /// Share the full width equally instead of scrolling.
    var fill = false
    @Namespace private var ns

    var body: some View {
        if fill {
            row.padding(.horizontal, Design.sideMargin)
                .sensoryFeedback(.selection, trigger: selection)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                row.padding(.horizontal, 20)
            }
            .scrollClipDisabled()
            .sensoryFeedback(.selection, trigger: selection)
        }
    }

    private var row: some View {
            HStack(spacing: 6) {
                ForEach(items) { item in
                    let on = item == selection
                    Button {
                        withAnimation(.snappy) { selection = item }
                    } label: {
                        HStack(spacing: 5) {
                            Text(L(title(item)))
                            if badge(item) > 0 {
                                Text("\(badge(item))")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(on ? Theme.text : Theme.background)
                                    .padding(.horizontal, 5)
                                    .frame(minWidth: 18, minHeight: 18)
                                    .background(on ? Theme.background : Theme.accent, in: Capsule())
                            }
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.85)
                        .padding(.horizontal, fill ? 6 : 14)
                        .frame(maxWidth: fill ? .infinity : nil)
                        .frame(height: 34)
                        .foregroundStyle(on ? Theme.background : Theme.text)
                        .background {
                            if on {
                                Capsule().fill(Theme.ink).matchedGeometryEffect(id: "on", in: ns)
                            } else {
                                Capsule().fill(Theme.card)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
    }
}
