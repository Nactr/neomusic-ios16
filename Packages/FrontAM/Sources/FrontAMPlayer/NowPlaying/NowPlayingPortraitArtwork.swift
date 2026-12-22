// Direct source port from MeloX (GPL-3.0), b8bc60f.
import FrontAMCore
import SwiftUI

enum NowPlayingPortraitCoordinateSpace {
    static let name = "nowPlayingPortraitPageContent"
}

struct NowPlayingPortraitArtwork: View {
    @EnvironmentObject private var player: PlayerState

    let song: PlayerTrack
    let isArtworkPage: Bool
    var decodeSize: CGSize? = nil
    var clipsToQueueEdges = false
    var cornerRadius: CGFloat = 12
    var fillsFrame = false
    var showsShadow: Bool? = nil
    var bottomFadeStrength: Double = 0
    var appliesBottomFadeMask = false
    var horizontalFade: NowPlayingLandscapeArtworkLayout.HorizontalFade = .none
    private var artworkTrack: PlayerTrack { player.presentedArtworkTrack ?? song }

    private var image: ArtworkImage {
        ArtworkImage(
            url: artworkTrack.coverURL,
            contentID: artworkTrack.id,
            artworkLoadID: artworkTrack.artworkLoadID,
            cornerRadius: cornerRadius,
            decodeSize: decodeSize,
            fillsFrame: fillsFrame
        )
    }

    var body: some View {
        Group {
            if clipsToQueueEdges {
                NowPlayingQueueArtworkSurface(artwork: image, mix: player.visualHandoff)
            } else {
                image.modifier(HandoffCover(handoff: player.visualHandoff, currentURL: artworkTrack.coverURL,
                                            decodeSize: decodeSize, cornerRadius: cornerRadius, fillsFrame: fillsFrame))
            }
        }
        .modifier(ImmersiveBottomFadeMask(strength: bottomFadeStrength, enabled: appliesBottomFadeMask))
        .modifier(ImmersiveHorizontalFadeMask(leadingFraction: horizontalFade.leadingFraction,
                                              trailingFraction: horizontalFade.trailingFraction))
        .geometryGroupCompat()
        .shadow(
            color: .black.opacity(shadowOpacity),
            radius: shadowRadius,
            y: shadowOffset
        )
        .accessibilityElement()
        .accessibilityLabel("\(artworkTrack.title)的封面")
    }

    private var shadowEnabled: Bool { showsShadow ?? isArtworkPage }

    private var shadowOpacity: Double {
        guard shadowEnabled else { return 0 }
        return player.isPlaying ? 0.34 : 0.18
    }

    private var shadowRadius: CGFloat {
        guard shadowEnabled else { return 0 }
        return player.isPlaying ? 26 : 14
    }

    private var shadowOffset: CGFloat {
        guard shadowEnabled else { return 0 }
        return player.isPlaying ? 15 : 8
    }

}

nonisolated private struct ImmersiveHorizontalFadeMask: ViewModifier, Animatable {
    var leadingFraction: Double
    var trailingFraction: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(leadingFraction, trailingFraction) }
        set {
            leadingFraction = newValue.first
            trailingFraction = newValue.second
        }
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        let leading = Float(min(max(leadingFraction, 0), 0.45))
        let trailing = Float(min(max(trailingFraction, 0), 0.45))
        // iOS 16: shader fade degraded to a linear-gradient mask.
        if leading > 0.0005 || trailing > 0.0005 {
            content.mask {
                LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: CGFloat(leading)),
                    .init(color: .black, location: 1 - CGFloat(trailing)),
                    .init(color: .clear, location: 1),
                ], startPoint: .leading, endPoint: .trailing)
            }
        } else {
            content
        }
    }
}

nonisolated private struct ImmersiveBottomFadeMask: ViewModifier, Animatable {
    var strength: Double
    let enabled: Bool

    var animatableData: Double {
        get { strength }
        set { strength = newValue }
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            let clamped = Float(min(max(strength, 0), 1))
            // iOS 16: shader fade degraded to a linear-gradient mask.
            if clamped > 0.0005 {
                content.mask {
                    LinearGradient(stops: [
                        .init(color: .black, location: 0),
                        .init(color: .black, location: 1 - CGFloat(clamped)),
                        .init(color: .clear, location: 1),
                    ], startPoint: .top, endPoint: .bottom)
                }
            } else {
                content
            }
        } else {
            content
        }
    }
}
