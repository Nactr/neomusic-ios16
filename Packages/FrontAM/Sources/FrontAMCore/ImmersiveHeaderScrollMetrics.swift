import CoreGraphics

/// Shared upward-scroll blur, fade, and parallax metrics for full-bleed immersive headers
/// across album, playlist, featured recommendation, hot chart, and artist detail pages.
package struct ImmersiveHeaderScrollMetrics: Equatable, Sendable {
    package static let fadeStartDistance: CGFloat = 150
    package static let fadeSpanDistance: CGFloat = 330
    // iOS 16 / SE3: radius 60 re-blurs a full-width artwork every scroll
    // frame. 16 reads the same under the opacity fade (the header is
    // already half-transparent where the radius peaks), and quantizing
    // to 4pt steps lets CoreAnimation reuse the blurred texture between
    // steps (only offset/opacity, which are cheap composites, change
    // per frame).
    package static let maxBlurRadius: CGFloat = 16
    package static let parallaxFactor: CGFloat = 0.6

    package let fadeProgress: CGFloat
    package let blurRadius: CGFloat
    package let opacity: Double
    package let parallaxOffset: CGFloat

    package init(scrollDistance: CGFloat, reduceMotion: Bool) {
        let upward = max(0, scrollDistance)
        let progress = min(1, max(0, (upward - Self.fadeStartDistance) / Self.fadeSpanDistance))
        self.fadeProgress = progress
        self.blurRadius = reduceMotion ? 0 : (Self.maxBlurRadius * progress / 4).rounded() * 4
        self.opacity = Double(1 - progress)
        self.parallaxOffset = reduceMotion ? 0 : upward * Self.parallaxFactor
    }
}
