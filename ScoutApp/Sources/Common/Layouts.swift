import SwiftUI

/// Ways the app can look, to try out in TestFlight. Classic is Scout as it ships; the App Store
/// build always uses it. Changing the layout rebuilds the app's pages (see ScoutApp).
enum LayoutStyle: String, CaseIterable, Identifiable {
    /// Scout as it is.
    case classic
    /// Layout 1: Scout's own look, a size bigger: bigger pictures and headlines everywhere, and a
    /// story opening on a tall picture with its headline on it.
    case bigger
    /// Layout 1: tall pictures with the headline set on them, stories opening on a full-screen picture.
    case immersive
    /// Layout 2: big picture cards with a serif headline on the picture and the key points under it.
    case magazine

    static let key = "scout.layout"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: return "Classic"
        case .bigger: return "Layout 1 · Scout, bigger"
        case .immersive: return "Layout 2 · Immersive"
        case .magazine: return "Layout 3 · Magazine"
        }
    }

    var note: String {
        switch self {
        case .classic: return "Scout as it is in the App Store."
        case .bigger: return "Scout's own look a size up: bigger pictures and headlines, stories open on a tall picture."
        case .immersive: return "Tall pictures with the headline on them; stories open on a full-screen picture."
        case .magazine: return "Big picture cards, serif headlines and the key points as bullets."
        }
    }

    static var current: LayoutStyle {
        #if APP_STORE
        return .classic
        #else
        return LayoutStyle(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .classic
        #endif
    }

    /// Layouts 2 and 3: stories open on a full-screen picture under floating buttons.
    static var isBig: Bool { current == .immersive || current == .magazine }
}

// MARK: - Pieces the new layouts share

/// Dark at the bottom (and a touch at the top), so white type reads on any picture.
struct PictureShade: View {
    var top: Double = 0.25
    var bottom: Double = 0.88
    var from: Double = 0.35

    var body: some View {
        LinearGradient(stops: [.init(color: .black.opacity(top), location: 0),
                               .init(color: .black.opacity(0), location: 0.18),
                               .init(color: .black.opacity(0), location: from),
                               .init(color: .black.opacity(bottom), location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .allowsHitTesting(false)
    }
}

/// "4H AGO · 12 SOURCES": the small line over a headline set on a picture.
struct PictureKicker: View {
    let story: Story

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "bolt.fill").font(.system(size: 10, weight: .bold))
            Text(Format.ago(story.published).uppercased())
            if story.outletCount > 1 { Text("· \(story.outletCount) sources".uppercased()) } else { Text("· \(story.outletName)".uppercased()) }
        }
        .font(.system(size: 11, weight: .semibold))
        .tracking(0.6)
        .foregroundStyle(.white.opacity(0.85))
        .lineLimit(1)
    }
}

extension LayoutStyle {
    /// A headline set on a picture.
    func pictureHeadline(_ size: CGFloat) -> Font {
        self == .magazine ? .system(size: size, weight: .semibold, design: .serif) : .system(size: size, weight: .heavy)
    }
}

/// Layout 1's story card: one tall picture, the headline and a line of summary on it.
struct ImmersiveCard: View {
    let story: Story
    var height: CGFloat = 430
    var headline: CGFloat = 26

    var body: some View {
        StoryImage(story: story)
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .overlay { PictureShade() }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 8) {
                    PictureKicker(story: story)
                    Text(story.title)
                        .font(LayoutStyle.immersive.pictureHeadline(headline))
                        .tracking(-0.3)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                        .lineLimit(5)
                        .minimumScaleFactor(0.85)
                        .shadow(color: .black.opacity(0.3), radius: 8, y: 2)
                    if let summary = story.summary, !summary.isEmpty, height > 300 {
                        Text(summary)
                            .font(.system(size: 15))
                            .foregroundStyle(.white.opacity(0.82))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    if !(story.stocks ?? []).isEmpty { TickerChips(story: story).environment(\.colorScheme, .dark) }
                }
                .padding(20)
            }
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
    }
}

/// Layout 2's story card: a tall picture with a serif headline on it, then the key points.
struct MagazineCard: View {
    let story: Story
    var height: CGFloat = 400
    var points = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StoryImage(story: story)
                .frame(height: height)
                .frame(maxWidth: .infinity)
                .overlay { PictureShade(top: 0.2, bottom: 0.8, from: 0.45) }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(story.outletName.uppercased())
                            .font(.system(size: 11, weight: .bold)).tracking(0.8)
                            .foregroundStyle(.white.opacity(0.8))
                        Text(story.title)
                            .font(LayoutStyle.magazine.pictureHeadline(27))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.leading)
                            .lineLimit(4)
                            .minimumScaleFactor(0.85)
                            .shadow(color: .black.opacity(0.3), radius: 6, y: 2)
                    }
                    .padding(20)
                }
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26, style: .continuous))
            let list = Array((story.keyPoints ?? []).prefix(points))
            VStack(alignment: .leading, spacing: 10) {
                if list.isEmpty, let summary = story.summary {
                    Text(summary).font(.system(size: 15)).foregroundStyle(Theme.text.opacity(0.85)).lineLimit(4)
                }
                ForEach(list, id: \.self) { p in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Circle().fill(Theme.accent).frame(width: 6, height: 6).offset(y: -2)
                        Text(p).font(.system(size: 15)).foregroundStyle(Theme.text.opacity(0.88))
                            .lineLimit(3).multilineTextAlignment(.leading)
                    }
                }
                HStack(spacing: 6) {
                    Text(Format.ago(story.published) + (story.outletCount > 1 ? " · \(story.outletCount) sources" : ""))
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.tertiary)
                    TickerChips(story: story)
                }
            }
            .padding(18)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}

/// Layout 2's list story: a wide picture on top, a serif headline and a line of summary under it.
struct MagazineRow: View {
    let story: Story

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StoryImage(story: story)
                .frame(height: 220)
                .frame(maxWidth: .infinity)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22, style: .continuous))
            VStack(alignment: .leading, spacing: 7) {
                SourceLine(story: story)
                Text(story.title)
                    .font(.system(size: 21, weight: .semibold, design: .serif))
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if let summary = story.summary, !summary.isEmpty {
                    Text(summary).font(.system(size: 14)).foregroundStyle(Theme.secondary).lineLimit(2)
                }
                HStack(spacing: 6) {
                    Text(Format.ago(story.published)).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.tertiary)
                    TickerChips(story: story)
                }
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// The top of a story in the new layouts: the picture from the very top of the screen, under the
/// floating back, play and menu buttons. Layout 1 sets the headline on the picture; Layout 2 lets
/// the picture fade into the page with the headline under it.
struct StoryCover: View {
    let story: Story
    let layout: LayoutStyle

    var body: some View {
        let height: CGFloat = layout == .immersive ? 520 : 440
        ZStack(alignment: .bottomLeading) {
            if story.imageURL != nil {
                StoryImage(story: story).frame(height: height).frame(maxWidth: .infinity)
            } else {
                Theme.track.frame(height: height)
            }
            if layout == .immersive {
                PictureShade(top: 0.45, bottom: 0.92, from: 0.3)
                VStack(alignment: .leading, spacing: 10) {
                    PictureKicker(story: story)
                    Text(story.title)
                        .font(layout.pictureHeadline(30))
                        .tracking(-0.4)
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .shadow(color: .black.opacity(0.3), radius: 8, y: 2)
                    if let summary = story.summary, !summary.isEmpty {
                        Text(summary.split(separator: ".").first.map { String($0) + "." } ?? summary)
                            .font(.system(size: 16)).foregroundStyle(.white.opacity(0.82))
                            .lineLimit(3)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 24)
            } else {
                // the picture melts into the page
                LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0),
                                       .init(color: .clear, location: 0.2)],
                               startPoint: .top, endPoint: .bottom)
                LinearGradient(colors: [.clear, Theme.background], startPoint: .center, endPoint: .bottom)
            }
        }
        .frame(height: height)
        .clipped()
        .overlay(alignment: .bottomTrailing) {
            if let credit = story.imageCredit, layout == .magazine {
                Text("Image: \(credit)")
                    .font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(.black.opacity(0.5), in: Capsule())
                    .foregroundStyle(.white)
                    .padding(.trailing, 14).padding(.bottom, 70)
            }
        }
    }
}
