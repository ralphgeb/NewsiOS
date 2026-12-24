import SwiftUI

/// Ways the app can look. Layout 2 (Immersive, with summary) is Scout's look, and the only one in
/// the App Store build; TestFlight can switch to the others to compare. Changing the layout
/// rebuilds the app's pages (see ScoutApp).
///
/// All three new layouts follow one rule: big tiles (briefing covers, big story cards, Today's
/// lead and top stories) carry the headline on the picture; the smaller story rows stay as they
/// were (headline beside a picture); every story opens on a big picture with its headline on it.
enum LayoutStyle: String, CaseIterable, Identifiable {
    /// Scout as it is.
    case classic
    /// Layout 1: big tiles are tall pictures with the headline and a line of summary on them.
    case immersive
    /// Layout 2: the headline on the picture, the summary and details under it on the card.
    case immersiveCard = "immersive2"
    /// Layout 3: big tiles run edge to edge, the full width of the screen, with square corners.
    case immersiveWide = "immersive3"

    static let key = "scout.layout"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: return "Classic"
        case .immersive: return "Layout 1 · Immersive"
        case .immersiveCard: return "Layout 2 · Immersive, with summary"
        case .immersiveWide: return "Layout 3 · Immersive, edge to edge"
        }
    }

    var note: String {
        switch self {
        case .classic: return "Scout's first look: smaller pictures, headlines under them."
        case .immersive: return "Big tiles are tall pictures with the headline and summary on them; stories open full screen."
        case .immersiveCard: return "Scout's look (as in the App Store): the headline on the picture, the summary under it on the card; stories open full screen."
        case .immersiveWide: return "Big tiles run the full width of the screen; stories open on a picture that melts into the page."
        }
    }

    /// Scout's look.
    static let standard = LayoutStyle.immersiveCard

    static var current: LayoutStyle {
        #if APP_STORE
        return standard
        #else
        return LayoutStyle(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? standard
        #endif
    }

    /// Any of the new layouts.
    static var isBig: Bool { current != .classic }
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

/// "⚡ 4H AGO · 12 SOURCES": the small line over a headline set on a picture.
struct PictureKicker: View {
    let story: Story

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "bolt.fill").font(.system(size: 10, weight: .bold))
            Text(Format.ago(story.published).uppercased())
            Text(story.outletCount > 1 ? "· \(story.outletCount) SOURCES" : "· \(story.outletName.uppercased())")
        }
        .font(.system(size: 11, weight: .semibold))
        .tracking(0.6)
        .foregroundStyle(.white.opacity(0.85))
        .lineLimit(1)
    }
}

/// A number in a circle, for Today's numbered top stories.
struct TileNumber: View {
    let number: Int

    var body: some View {
        Text("\(number)")
            .font(Theme.number(15, weight: .bold))
            .frame(width: 30, height: 30)
            .background(.white, in: Circle())
            .foregroundStyle(.black)
    }
}

extension View {
    /// Layout 3: the tile runs edge to edge (out through the page's side margins), square-cornered.
    @ViewBuilder func tileShape(radius: CGFloat = 28) -> some View {
        if LayoutStyle.current == .immersiveWide {
            self.padding(.horizontal, -Design.sideMargin)
        } else {
            self.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }
}

/// A big tile in the new layouts: the picture with the headline on it, and in Layout 2 the summary
/// and details under it on the card.
struct BigTile: View {
    let story: Story?
    /// The headline (the briefing's own, when it has one).
    var title: String
    var text: String? = nil
    var picture: URL? = nil
    var number: Int? = nil
    /// A small line over the headline in place of the story's time and sources.
    var label: String? = nil
    var height: CGFloat = 430
    var headline: CGFloat = 27
    /// Room kept clear on the right of the headline (for a play button sitting there).
    var trailingRoom: CGFloat = 0

    private var layout: LayoutStyle { LayoutStyle.current }
    private var underneath: Bool { layout == .immersiveCard }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            picturePart
            if underneath { details.padding(18) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(underneath ? Theme.card : Color.clear)
        .tileShape()
        .shadow(color: .black.opacity(layout == .immersiveWide ? 0 : 0.12), radius: 14, y: 6)
    }

    private var picturePart: some View {
        StoryImage(story: story, url: picture)
            .frame(height: underneath ? height * 0.82 : height)
            .frame(maxWidth: .infinity)
            .overlay { PictureShade(bottom: underneath ? 0.78 : 0.9, from: underneath ? 0.45 : 0.32) }
            .overlay(alignment: .topLeading) {
                if let number { TileNumber(number: number).padding(14) }
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 8) {
                    if let label {
                        Text(label.uppercased()).font(.system(size: 11, weight: .semibold)).tracking(0.6)
                            .foregroundStyle(.white.opacity(0.85)).lineLimit(1)
                    } else if let story {
                        PictureKicker(story: story)
                    }
                    Text(title)
                        .font(Theme.headline(headline, weight: .heavy))
                        .tracking(-0.3)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                        .lineLimit(5)
                        .minimumScaleFactor(0.85)
                        .shadow(color: .black.opacity(0.3), radius: 8, y: 2)
                    if !underneath, let text, !text.isEmpty {
                        Text(text)
                            .font(.system(size: 15))
                            .foregroundStyle(.white.opacity(0.82))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                }
                .padding(.leading, layout == .immersiveWide ? 20 + Design.sideMargin : 20)
                .padding(.trailing, 20 + trailingRoom)
                .padding(.bottom, 20)
            }
            .clipped()
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let text, !text.isEmpty {
                Text(text).font(.system(size: 15)).foregroundStyle(Theme.text.opacity(0.85)).lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
            if let story {
                HStack(spacing: 6) {
                    SourceLine(story: story)
                    TickerChips(story: story)
                }
            }
        }
    }
}

/// The top of an opened story in the new layouts: the picture from the very top of the screen,
/// under the floating back, play and menu buttons, with the headline on it. Layout 3 lets the
/// picture melt into the page and sets the headline on the melt.
struct StoryCover: View {
    let story: Story

    var body: some View {
        let melt = LayoutStyle.current == .immersiveWide
        let height: CGFloat = melt ? 540 : 560
        ZStack(alignment: .bottomLeading) {
            if story.imageURL != nil {
                StoryImage(story: story).frame(height: height).frame(maxWidth: .infinity)
            } else {
                Theme.track.frame(height: height)
            }
            if melt {
                LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0),
                                       .init(color: .clear, location: 0.2)],
                               startPoint: .top, endPoint: .bottom)
                LinearGradient(stops: [.init(color: .clear, location: 0.35),
                                       .init(color: Theme.background.opacity(0.85), location: 0.72),
                                       .init(color: Theme.background, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            } else {
                PictureShade(top: 0.45, bottom: 0.92, from: 0.3)
            }
            VStack(alignment: .leading, spacing: 10) {
                if melt {
                    HStack(spacing: 6) {
                        SourceLine(story: story)
                        Text("· \(Format.ago(story.published))").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.tertiary)
                    }
                } else {
                    PictureKicker(story: story)
                }
                Text(story.title)
                    .font(Theme.headline(30, weight: .heavy))
                    .tracking(-0.4)
                    .foregroundStyle(melt ? Theme.text : .white)
                    .fixedSize(horizontal: false, vertical: true)
                    .shadow(color: .black.opacity(melt ? 0 : 0.3), radius: 8, y: 2)
                if !melt, let summary = story.summary, !summary.isEmpty {
                    Text(summary.split(separator: ".").first.map { String($0) + "." } ?? summary)
                        .font(.system(size: 16)).foregroundStyle(.white.opacity(0.82))
                        .lineLimit(3)
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, melt ? 6 : 24)
        }
        .frame(height: height)
        .clipped()
    }
}
