import SwiftUI

public struct NowPlayingPlayPauseIcon: View {
    let isPlaying: Bool
    let reducesMotion: Bool
    var playOffsetX: CGFloat = 1.8

    public init(isPlaying: Bool, reducesMotion: Bool, playOffsetX: CGFloat = 1.8) {
        self.isPlaying = isPlaying; self.reducesMotion = reducesMotion; self.playOffsetX = playOffsetX
    }

    public var body: some View {
        ZStack {
            if isPlaying {
                Image(systemName: "pause.fill")
                    .resizable()
                    .scaledToFit()
                    .fontWeight(.medium)
                    .transition(morphTransition)
            } else {
                Image(systemName: "play.fill")
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(0.99)
                    .offset(x: playOffsetX)
                    .transition(morphTransition)
            }
        }
        .animation(reducesMotion ? nil : .spring(response: 0.50, dampingFraction: 0.64), value: isPlaying)
    }

    private var morphTransition: AnyTransition {
        if reducesMotion {
            return .opacity
        }
        // iOS 16: the Transition protocol / TransitionPhase are iOS 17.
        // Asymmetric scale+opacity approximates the old phase-based morph
        // (appear from 0.14 with the spring, disappear to 0.10 easeInOut);
        // the separate opacity timing is folded into each side's animation.
        return .asymmetric(
            insertion: .scale(scale: 0.14)
                .combined(with: .opacity)
                .animation(.spring(response: 0.50, dampingFraction: 0.64)),
            removal: .scale(scale: 0.10)
                .combined(with: .opacity)
                .animation(.easeInOut(duration: 0.15))
        )
    }
}

struct NowPlayingPlayGlyph: View {
    let cornerRadius: CGFloat
    var verticalInset: CGFloat = 0.05

    var body: some View {
        let shape = NowPlayingPlayShape(inset: cornerRadius, verticalInset: verticalInset)
        ZStack {
            shape.fill()
            shape.stroke(style: StrokeStyle(lineWidth: cornerRadius * 2, lineJoin: .round))
        }
        .compositingGroup()
    }
}

private struct NowPlayingPlayShape: Shape {
    let inset: CGFloat
    let verticalInset: CGFloat

    func path(in bounds: CGRect) -> Path {
        let vertical = bounds.height * verticalInset
        let rect = bounds.insetBy(dx: inset, dy: inset + vertical)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
