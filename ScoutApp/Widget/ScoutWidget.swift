import SwiftUI
import WidgetKit

@main
struct ScoutWidgets: WidgetBundle {
    // the widgets speak the app's language (Settings › Language)
    init() { LanguageBundle.apply(AppLanguage.current) }

    var body: some Widget {
        ListenWidget()
        BriefingWidget()
        HeadlinesWidget()
    }
}

struct BriefingEntry: TimelineEntry {
    let date: Date
    let digest: BriefingDigest
    /// The look from Settings when this entry was made, so a color change reloads the widget in it.
    var appearance: Appearance = Appearance.load()
}

struct BriefingProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> BriefingEntry {
        Appearance.current = Appearance.load()
        LanguageBundle.apply(AppLanguage.current)   // the app's language now, not when the widget process started
        return BriefingEntry(date: .now, digest: .sample)
    }

    func snapshot(for config: BriefingConfig, in context: Context) async -> BriefingEntry {
        Appearance.current = Appearance.load()
        LanguageBundle.apply(AppLanguage.current)   // the app's language now, not when the widget process started
        return BriefingEntry(date: .now, digest: context.isPreview ? .sample : (cachedDigest(config.section.topic) ?? .sample))
    }

    /// The widget fetches the briefing itself, so it updates even when Scout isn't opened.
    func timeline(for config: BriefingConfig, in context: Context) async -> Timeline<BriefingEntry> {
        Appearance.current = Appearance.load()
        LanguageBundle.apply(AppLanguage.current)   // the app's language now, not when the widget process started
        let topic = config.section.topic
        var digest = cachedDigest(topic)
        if let data = try? await Feed.fetchFresh(Feed.briefing), let b = Feed.decodeBriefing(data) {
            digest = BriefingDigest(briefing: b, topic: topic) ?? digest
        }
        let entry = BriefingEntry(date: .now, digest: digest ?? .sample)
        return Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(60 * 60)))
    }

    private func cachedDigest(_ topic: Topic) -> BriefingDigest? {
        Feed.cached(Feed.briefing).flatMap(Feed.decodeBriefing).flatMap { BriefingDigest(briefing: $0, topic: topic) }
    }
}

struct BriefingWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Shared.widgetKind, intent: BriefingConfig.self, provider: BriefingProvider()) { entry in
            BriefingWidgetView(entry: entry)
                .scoutLanguage()
                // that section's page in News, from the top
                .widgetURL(URL(string: "scout://news?section=\(entry.digest.topic.rawValue)"))
        }
        .configurationDisplayName("Briefing")
        .description("A section's briefing: its headline and top stories. Touch and hold, then Edit Widget, to pick the section.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}

struct BriefingWidgetView: View {
    let entry: BriefingEntry
    @Environment(\.widgetFamily) private var family

    @Environment(\.colorScheme) private var scheme

    private var d: BriefingDigest { entry.digest }

    /// Plain colors worked out here from the saved look, rather than colors that change with
    /// light and dark later, which a widget can't always carry over to the Home Screen.
    private var palette: PaletteColors { entry.appearance.colors(for: scheme == .dark ? .dark : .light) }
    private var ink: Color { palette.ink.color }
    private var text: Color { palette.textColor.color }
    private var accent: Color { entry.appearance.accent.color }

    var body: some View {
        content
            .containerBackground(for: .widget) { palette.background.color }
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .systemMedium: medium
        case .systemLarge: large
        case .accessoryRectangular: rectangular
        case .accessoryInline: Text(L(d.title))
        default: small
        }
    }

    private var label: some View {
        HStack(spacing: 6) {
            Circle().fill(accent).frame(width: 6, height: 6)
            Text(d.topic.title + (d.generated.map { " · \(Format.time($0))" } ?? ""))
                .font(.system(size: 10, weight: .semibold))
                .tracking(Theme.tracking(1))
                .textCase(.uppercase)
                .foregroundStyle(text.opacity(0.5))
                .lineLimit(1)
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            label
            Text(L(d.title))
                .font(Theme.headline(16, weight: .bold))
                .foregroundStyle(text)
                .lineLimit(5)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 7) {
            label
            Text(L(d.title))
                .font(Theme.headline(17, weight: .bold))
                .foregroundStyle(text)
                .lineLimit(2)
            lines(2)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 10) {
            label
            Text(L(d.title))
                .font(Theme.headline(21, weight: .bold))
                .foregroundStyle(text)
                .lineLimit(3)
            if let s = d.summary {
                Text(L(s)).font(.system(size: 13)).foregroundStyle(text.opacity(0.75)).lineLimit(4)
            }
            Rectangle().fill(ink.opacity(0.08)).frame(height: 0.5)
            lines(5)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func lines(_ n: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(d.lines.prefix(n).enumerated()), id: \.offset) { i, line in
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text("\(i + 1)").font(Theme.number(12, weight: .bold)).foregroundStyle(text.opacity(0.28))
                    Text(L(line)).font(.system(size: 13, weight: .medium)).foregroundStyle(text).lineLimit(2)
                }
            }
        }
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(L(d.label)).font(.system(size: 11, weight: .semibold)).textCase(.uppercase).widgetAccentable()
            Text(L(d.title)).font(.system(size: 14, weight: .semibold)).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
