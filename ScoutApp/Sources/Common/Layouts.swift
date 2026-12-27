import SwiftUI

// Scout's picture-led look: big tiles (briefing covers, big story cards, Today's lead and top
// stories) carry the headline on the picture with the summary under it on the card; the smaller
// story rows keep the headline beside a picture; every story opens on a full-screen picture with
// its headline on it.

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

/// "⚡ 4H AGO · 12 SOURCES" (or "UPDATED 1H AGO" for a developing story): the small line over a headline set on a picture.
struct PictureKicker: View {
    let story: Story

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "bolt.fill").font(.system(size: 10, weight: .bold))
            Text(verbatim: story.isDeveloping ? F("Updated %@", Format.ago(story.latestReport)).uppercased() : Format.ago(story.published).uppercased())
            Text(story.outletCount > 1 ? "· \(story.outletCount) SOURCES" : "· \(story.outletName.uppercased())")
        }
        .font(.system(size: 11, weight: .semibold))
        .tracking(Theme.tracking(0.7))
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

/// A big tile: the picture with the headline on it, then the summary, the outlet and the
/// companies on the card under it.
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
    /// Room kept clear on the right for a button set on the picture's bottom edge.
    var trailingRoom: CGFloat = 0
    /// Square bottom corners, for a tile with more of its card under it.
    var joined = false

    private static let radius: CGFloat = 26
    /// The height of the picture part.
    static func pictureHeight(_ height: CGFloat) -> CGFloat { height * 0.82 }

    private var shape: UnevenRoundedRectangle {
        let r = Self.radius, b = joined ? 0 : Self.radius
        return UnevenRoundedRectangle(topLeadingRadius: r, bottomLeadingRadius: b, bottomTrailingRadius: b,
                                      topTrailingRadius: r, style: .continuous)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            picturePart
            details
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
        .clipShape(shape)
        .contentShape(shape)
    }

    private var picturePart: some View {
        StoryImage(story: story, url: picture)
            .frame(height: Self.pictureHeight(height))
            .frame(maxWidth: .infinity)
            .overlay { PictureShade(bottom: 0.8, from: 0.42) }
            .overlay(alignment: .topLeading) {
                if let number { TileNumber(number: number).padding(14) }
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 8) {
                    if let label {
                        Text(L(label.uppercased())).font(.system(size: 11, weight: .semibold)).tracking(Theme.tracking(0.7))
                            .foregroundStyle(.white.opacity(0.85)).lineLimit(1)
                    } else if let story {
                        PictureKicker(story: story)
                    }
                    Text(L(title))
                        .font(Theme.headline(headline, weight: .heavy))
                        .tracking(Theme.tracking(-0.4))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                        .lineLimit(4)
                        .minimumScaleFactor(0.85)
                        .shadow(color: .black.opacity(0.3), radius: 8, y: 2)
                }
                .padding(.leading, 20)
                .padding(.trailing, 20 + trailingRoom)
                .padding(.bottom, 18)
            }
            .clipped()
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let text, !text.isEmpty {
                Text(L(text)).font(.system(size: 15)).lineSpacing(2).foregroundStyle(Theme.text.opacity(0.85)).lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .padding(.trailing, trailingRoom)
            }
            if let story {
                SourceLine(story: story)
                // the companies on a line of their own, so none is cut short
                if !(story.stocks ?? []).isEmpty { TickerChips(story: story, limit: 4) }
            }
        }
    }
}

/// The top of an opened story: the picture from the very top of the screen, under the floating
/// back, play and menu buttons, with the headline on it.
struct StoryCover: View {
    let story: Story

    var body: some View {
        let height: CGFloat = 560
        ZStack(alignment: .bottomLeading) {
            if story.imageURL != nil {
                StoryImage(story: story).frame(height: height).frame(maxWidth: .infinity)
            } else {
                Theme.track.frame(height: height)
            }
            PictureShade(top: 0.45, bottom: 0.92, from: 0.3)
            VStack(alignment: .leading, spacing: 10) {
                PictureKicker(story: story)
                Text(L(story.title))
                    .font(Theme.headline(30, weight: .heavy))
                    .tracking(Theme.tracking(-0.5))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                    .shadow(color: .black.opacity(0.3), radius: 8, y: 2)
                if let summary = story.summary, !summary.isEmpty {
                    Text(summary.split(separator: ".").first.map { String($0) + "." } ?? summary)
                        .font(.system(size: 16)).lineSpacing(2).foregroundStyle(.white.opacity(0.82))
                        .lineLimit(3)
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 24)
        }
        .frame(height: height)
        .clipped()
    }
}
