import SafariServices
import SwiftUI

/// A link to open in the in-app browser.
struct WebLink: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

/// One story at a time. Swipe left for the next story in the list you came from, right for the
/// previous one; swipe from the left edge to go back.
struct StoryPager: View {
    @EnvironmentObject private var store: NewsStore
    @ObservedObject private var speaker = Speaker.shared
    @Environment(\.scoutTab) private var tab
    @Environment(\.isPresented) private var isPresented
    /// Counted as open in its tab (once, however it's left).
    @State private var counted = false
    let route: StoryRoute
    @State private var current: String?
    @State private var reading: WebLink?
    /// The opened iPhone Duo: each story shows the rest underneath.
    @Environment(\.duoInner) private var duoInner

    init(route: StoryRoute) {
        self.route = route
        _current = State(initialValue: route.id)
    }

    private var ids: [String] {
        let seq = route.sequence.filter { store.story($0) != nil }
        return seq.contains(route.id) ? seq : [route.id]
    }

    private var story: Story? { store.story(current ?? route.id) }

    private func leave() {
        guard counted else { return }
        counted = false
        TabBarState.shared.storyPage(in: tab, open: false)
    }

    @Environment(\.scoutDuo) private var duo

    var body: some View {
        let list = ids
        // the Duo: each story exactly the width there is, read as the screen opens, closes or turns
        DuoMeasured(on: duo) { width in
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.element) { i, id in
                    StoryDetailView(id: id, position: i, count: list.count,
                                    next: i + 1 < list.count ? store.story(list[i + 1]) : nil,
                                    onNext: { withAnimation(.snappy) { current = list[i + 1] } },
                                    onOpen: { reading = WebLink(url: $0) },
                                    others: duoInner ? Array((list[(i + 1)...] + list[..<i]).prefix(12)) : [],
                                    onPick: { picked in withAnimation(.snappy) { current = picked } })
                        .modifier(StoryWidth(duo: duo, width: width))
                        .id(id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $current)
        }
        // every story you read goes into History: once you've stayed on it a moment, so a swipe
        // never waits for it
        .task(id: current) {
            // the pictures either side ready in memory, so a swipe never shows an empty box
            if let i = list.firstIndex(of: current ?? route.id) {
                let near = list[max(0, i - 1)..<min(list.count, i + 4)]
                ImageLoader.shared.prepare(near.compactMap { store.story($0)?.imageURL })
            }
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled, let story { store.remember(story); Usage.count("story") }
        }
        .scrollIndicators(.hidden)
        .scrollDisabled(list.count < 2)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(LayoutStyle.isBig && !duo ? "" : story?.outletName ?? "Story")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        // the new layouts: the buttons float over the picture, with no bar behind them
        .toolbarBackground(LayoutStyle.isBig && !duo ? .hidden : .automatic, for: .navigationBar)
        // a story's own bottom bar (Read on, and the player) takes the tab bar's place: the tab
        // hides its bar while the story is open, and shows it again the moment you go back
        .onAppear { if !counted { counted = true; TabBarState.shared.storyPage(in: tab, open: true) } }
        .onChange(of: isPresented) { _, shown in if !shown { leave() } }
        .onDisappear { leave() }
        .toolbar {
            if let story {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    // listen to the story, in the accent; saving and sharing sit in the menu
                    StoryListenButton(story: story)
                    Menu {
                        Button {
                            withAnimation(.snappy) { store.toggleSaved(story) }
                        } label: {
                            Label(store.isSaved(story.id) ? "Remove from Saved" : "Save",
                                  systemImage: store.isSaved(story.id) ? "bookmark.slash" : "bookmark")
                        }
                        if let url = story.lead?.url {
                            ShareLink(item: url, subject: Text(story.title)) { Label("Share", systemImage: "square.and.arrow.up") }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            // Read on the outlet's site; while something plays it takes a third and the player the rest
            let playingNow = speaker.now != nil
            GeometryReader { g in
                HStack(spacing: 8) {
                    if let story, let url = story.lead?.url {
                        Button { reading = WebLink(url: url) } label: {
                            HStack(spacing: 7) {
                                Favicon(host: story.lead?.host, size: 16)
                                Text(playingNow ? story.outletName : "Read on \(story.outletName)").lineLimit(1)
                                if !playingNow { Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .bold)) }
                            }
                            .font(.system(size: playingNow ? 13 : 15, weight: .semibold))
                            .foregroundStyle(Theme.text)
                            .padding(.horizontal, 12)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .scoutGlass(Capsule())
                        }
                        .buttonStyle(PressStyle())
                        .frame(width: playingNow ? (g.size.width - 8) / 3 : g.size.width)
                        .accessibilityLabel("Read on \(story.outletName)")
                    }
                    if playingNow {
                        NowPlayingBar(look: .story, current: story?.id)
                    }
                }
            }
            .frame(height: 50)
            .padding(.horizontal, Design.sideMargin + 6)
            .padding(.top, 8)
            // down where the tab bar sits
            .padding(.bottom, -6)
            .animation(.snappy, value: playingNow)
        }
        .sheet(item: $reading) { link in
            SafariView(url: link.url).ignoresSafeArea()
        }
        .sensoryFeedback(.selection, trigger: current)
        .sensoryFeedback(.success, trigger: story.map { store.isSaved($0.id) } ?? false)
        .tint(Theme.ink)
    }
}

struct StoryDetailView: View {
    @EnvironmentObject private var store: NewsStore
    let id: String
    let position: Int
    let count: Int
    let next: Story?
    let onNext: () -> Void
    let onOpen: (URL) -> Void
    /// The opened iPhone Duo upright: the rest of the stories, in a grid under this one.
    var others: [String] = []
    var onPick: (String) -> Void = { _ in }
    @Environment(\.scoutWide) private var wide
    @Environment(\.duoInner) private var duoInner

    var body: some View {
        if wide || duoInner, let s = store.story(id) {
            // the opened Duo: the picture and the headline on the left, everything else on the right
            TwoColumns {
                VStack(alignment: .leading, spacing: 16) {
                    if s.imageURL != nil {
                        StoryImage(story: s)
                            .aspectRatio(3 / 2, contentMode: .fit)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    }
                    head(s)
                    // market impact sits under the headline, on the left
                    if !(s.stocks ?? []).isEmpty || !(s.marketTake ?? "").isEmpty { MarketImpactCard(story: s) }
                }
            } right: {
                VStack(alignment: .leading, spacing: 14) {
                    summaryCard(s)
                    coverage(s)
                    if !others.isEmpty {
                        moreGrid
                    } else if let next {
                        upNext(next)
                    }
                    Text("Summary, odds and market effects are written by AI and can be wrong. Not financial advice.")
                        .font(.system(size: 12)).foregroundStyle(Theme.tertiary)
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                }
                .padding(.bottom, 24)
            }
        } else {
            narrow
        }
    }

    @ViewBuilder private var narrow: some View {
        if LayoutStyle.isBig, let s = store.story(id) { cover(s, layout: LayoutStyle.current) } else { classic }
    }

    /// The new layouts: the picture from the top of the screen, under the floating buttons.
    private func cover(_ s: Story, layout: LayoutStyle) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                StoryCover(story: s, layout: layout)
                VStack(alignment: .leading, spacing: 14) {
                    if layout == .magazine {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 6) {
                                SourceLine(story: s)
                                Text("· \(Format.ago(s.published))").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.tertiary)
                            }
                            Text(s.title)
                                .font(.system(size: 30, weight: .semibold, design: .serif))
                                .foregroundStyle(Theme.text)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 4)
                        .padding(.top, -96)
                    } else {
                        HStack(spacing: 6) {
                            SourceLine(story: s)
                            Text("· \(Format.ago(s.published))").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.tertiary)
                        }
                        .padding(.horizontal, 4)
                    }
                    summaryCard(s)
                    if !(s.stocks ?? []).isEmpty || !(s.marketTake ?? "").isEmpty { MarketImpactCard(story: s) }
                    coverage(s)
                    if let next { upNext(next) }
                    Text("Summary, odds and market effects are written by AI and can be wrong. Not financial advice.")
                        .font(.system(size: 12)).foregroundStyle(Theme.tertiary)
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.horizontal, 24)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .ignoresSafeArea(edges: .top)
        .scrollIndicators(.hidden)
    }

    private var classic: some View {
        ScrollView {
            if let s = store.story(id) {
                VStack(alignment: .leading, spacing: 14) {
                    if s.imageURL != nil {
                        StoryImage(story: s)
                            .frame(height: Design.bigger ? 440 : 250)
                            .overlay {
                                // Layout 1: the headline on the picture, in Scout's own type
                                if Design.bigger {
                                    PictureShade(top: 0.15, bottom: 0.85, from: 0.4)
                                    VStack(alignment: .leading, spacing: 8) {
                                        Spacer()
                                        HStack(spacing: 4) {
                                            Text(s.outletName)
                                            if s.outletCount > 1 { Text("+\(s.outletCount - 1)") }
                                            Text("· \(Format.ago(s.published))")
                                        }
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.8))
                                        Text(s.title)
                                            .font(Theme.headline(28, weight: .bold))
                                            .foregroundStyle(.white)
                                            .fixedSize(horizontal: false, vertical: true)
                                            .shadow(color: .black.opacity(0.25), radius: 8, y: 2)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(20)
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: Design.bigger ? 28 : 22, style: .continuous))
                            .overlay(alignment: Design.bigger ? .topTrailing : .bottomTrailing) {
                                if let credit = s.imageCredit {
                                    Text("Image: \(credit)")
                                        .font(.system(size: 10, weight: .semibold))
                                        .padding(.horizontal, 7).padding(.vertical, 3)
                                        .background(.black.opacity(0.5), in: Capsule())
                                        .foregroundStyle(.white)
                                        .padding(10)
                                }
                            }
                    }
                    head(s, title: !(Design.bigger && s.imageURL != nil))
                    summaryCard(s)
                    if !(s.stocks ?? []).isEmpty || !(s.marketTake ?? "").isEmpty { MarketImpactCard(story: s) }
                    coverage(s)
                    if count > 1 {
                        Text("Story \(position + 1) of \(count) · swipe for the next or previous story")
                            .font(.system(size: 12)).foregroundStyle(Theme.tertiary)
                            .frame(maxWidth: .infinity)
                    }
                    if !others.isEmpty {
                        moreGrid
                    } else if let next {
                        upNext(next)
                    }
                    Text("Summary, odds and market effects are written by AI and can be wrong. Not financial advice.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.tertiary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 24)
                }
                .padding(.horizontal, Design.bigger ? 12 : 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            } else {
                EmptyCard(symbol: "newspaper", title: "This story has gone", text: "It's no longer in the latest news.")
                    .padding(20)
            }
        }
        .scrollIndicators(.hidden)
    }

    private func head(_ s: Story, title: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if title {
                HStack(spacing: 6) {
                    SourceLine(story: s)
                    Text("· \(Format.ago(s.published))").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.tertiary)
                }
                Text(s.title)
                    .font(Theme.headline(26, weight: .bold))
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach((s.isDesign ? [] : [s.newsSection.title]) + (s.topics ?? []).filter { $0 != "Other" }, id: \.self) { t in
                        Text(t)
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 8)
                            .frame(height: 20)
                            .background(Theme.track, in: Capsule())
                            .foregroundStyle(Theme.secondary)
                    }
                }
            }
            .scrollClipDisabled()
        }
        .padding(.horizontal, 4)
    }

    private func summaryCard(_ s: Story) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle().fill(Theme.accent).frame(width: 7, height: 7)
                Text("Scout AI summary").scoutLabel()
            }
            Text(s.summary ?? s.claim ?? "")
                .font(.system(size: 16))
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            if let points = s.keyPoints, !points.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(points, id: \.self) { p in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Circle().fill(Theme.ink.opacity(0.4)).frame(width: 5, height: 5).offset(y: -2)
                            Text(p).font(.system(size: 15)).foregroundStyle(Theme.text.opacity(0.85))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .scoutCard()
    }

    private func coverage(_ s: Story) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHead(title: "Coverage", detail: "\(s.outletCount) source\(s.outletCount > 1 ? "s" : "")")
            VStack(spacing: 0) {
                let sources = s.sources ?? []
                ForEach(Array(sources.enumerated()), id: \.offset) { i, src in
                    Button {
                        if let url = src.url { onOpen(url) }
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Favicon(host: src.host, size: 18).padding(.top, 1)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 4) {
                                    Text(src.name).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text)
                                    Text("· \(Format.ago(src.published))").font(.system(size: 12)).foregroundStyle(Theme.tertiary)
                                }
                                if let t = src.title {
                                    Text(t).font(.system(size: 14)).foregroundStyle(Theme.secondary).lineLimit(3)
                                        .multilineTextAlignment(.leading)
                                }
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.tertiary)
                                .padding(.top, 3)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
                    .disabled(src.url == nil)
                    if i < sources.count - 1 {
                        Rectangle().fill(Theme.hairline).frame(height: 0.5).padding(.leading, 44)
                    }
                }
            }
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
    }

    /// The opened iPhone Duo upright: the rest of the stories in two columns under this one.
    private var moreGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("More stories").scoutLabel().padding(.top, 10)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14, alignment: .top),
                                GridItem(.flexible(), spacing: 14, alignment: .top)], spacing: 14) {
                ForEach(others.compactMap { store.story($0) }) { n in
                    Button { onPick(n.id) } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            StoryImage(story: n)
                                .aspectRatio(16 / 10, contentMode: .fill)
                                .frame(maxWidth: .infinity)
                                .frame(height: 130)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            Text(n.title)
                                .font(Theme.headline(16))
                                .foregroundStyle(Theme.text)
                                .lineLimit(3)
                                .multilineTextAlignment(.leading)
                            Text("\(n.outletName) · \(Format.ago(n.published))")
                                .font(.system(size: 12)).foregroundStyle(Theme.tertiary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .scoutCard(padding: 12)
                    }
                    .buttonStyle(PressStyle())
                }
            }
        }
    }

    private func upNext(_ n: Story) -> some View {
        Button(action: onNext) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Up next").scoutLabel()
                    Text(n.title).font(Theme.headline(16)).foregroundStyle(Theme.text).lineLimit(3)
                        .multilineTextAlignment(.leading)
                    Text("\(n.outletName) · \(Format.ago(n.published))").font(.system(size: 12)).foregroundStyle(Theme.tertiary)
                }
                Spacer(minLength: 0)
                StoryImage(story: n)
                    .frame(width: 72, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .scoutCard(padding: 16)
        }
        .buttonStyle(PressStyle())
    }
}

/// A story's width in the pager: the screen's on an ordinary iPhone (as always); on the Duo the
/// width measured in the same pass.
private struct StoryWidth: ViewModifier {
    let duo: Bool
    let width: CGFloat
    func body(content: Content) -> some View {
        if duo { content.frame(width: width) } else { content.containerRelativeFrame(.horizontal) }
    }
}

/// Which companies the story could move, up or down, and by how much.
struct MarketImpactCard: View {
    let story: Story

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Market impact").scoutLabel()
                Spacer()
                if story.impactLevel > 0, let level = story.overallImpact {
                    Text("\(level.capitalized) impact").font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 8).frame(height: 20)
                        .background(Theme.track, in: Capsule()).foregroundStyle(Theme.secondary)
                }
            }
            if let take = story.marketTake, !take.isEmpty {
                Text(take).font(.system(size: 15)).foregroundStyle(Theme.text.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(story.stocks ?? [], id: \.ticker) { k in
                NavigationLink(value: TickerRoute(ticker: k.ticker, name: k.name)) {
                    HStack(alignment: .top, spacing: 12) {
                        Monogram(name: k.name, ticker: k.ticker)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(k.name ?? k.ticker).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text)
                                Text(k.ticker).font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(Theme.tertiary)
                            }
                            if let r = k.reason {
                                Text(r).font(.system(size: 13)).foregroundStyle(Theme.secondary).multilineTextAlignment(.leading)
                            }
                        }
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 5) {
                            HStack(spacing: 3) {
                                Image(systemName: Direction.arrow(k.direction)).font(.system(size: 10, weight: .bold))
                                Text(Direction.word(k.direction)).font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundStyle(k.direction == "down" ? Theme.accent : Theme.ink)
                            ImpactDots(level: Impact.level(k.impact))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
            }
        }
        .scoutCard()
    }
}

/// ●○○ low to ●●● high.
struct ImpactDots: View {
    let level: Int

    var body: some View {
        HStack(spacing: 3) {
            ForEach(1...3, id: \.self) { i in
                Circle().fill(i <= max(1, level) ? Theme.ink : Theme.track).frame(width: 5, height: 5)
            }
        }
        .accessibilityLabel(["Low", "Low", "Medium", "High"][min(3, max(0, level))] + " impact")
    }
}

/// A company's initials in a quiet circle.
struct Monogram: View {
    let name: String?
    let ticker: String

    var body: some View {
        Text(initials)
            .font(.system(size: initials.count > 3 ? 10 : 12, weight: .bold, design: .rounded))
            .foregroundStyle(Theme.text)
            .frame(width: 36, height: 36)
            .background(Theme.track, in: Circle())
    }

    private var initials: String {
        let t = ticker.split(whereSeparator: { ".-=^".contains($0) }).first.map(String.init) ?? ""
        if !t.isEmpty, Int(t) == nil { return String(t.prefix(4)).uppercased() }
        let words = (name ?? "?").split(separator: " ")
        return words.count > 1 ? "\(words[0].prefix(1))\(words[1].prefix(1))".uppercased() : String((words.first ?? "?").prefix(2)).uppercased()
    }
}

/// Lays chips out in rows, wrapping as needed.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0, x + s.width > width { x = 0; y += row + spacing; row = 0 }
            x += s.width + spacing
            row = max(row, s.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX, x + s.width > bounds.maxX { x = bounds.minX; y += row + spacing; row = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            row = max(row, s.height)
        }
    }
}

struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let vc = SFSafariViewController(url: url)
        vc.preferredControlTintColor = UIColor(Theme.ink)
        vc.dismissButtonStyle = .close
        return vc
    }

    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}
