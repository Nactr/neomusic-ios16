import FrontAMCore
import SwiftUI

struct RoamingFanBackdrop: View {
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var clock = PausableAnimationClock()
    private static let playbackRate = 0.58

    private var runs: Bool { isActive && !reduceMotion }

    // Jewel inks lifted from RoamingFan.metal's tidalInks palette
    // (violet <-> sapphire <-> emerald-jade). The upstream card is a
    // stitchable SwiftUI shader (iOS 17+); on iOS 16 the port originally
    // degraded it to a translucent *white* gradient, which rendered as a
    // blank white card over the system-background card shell (white text
    // included). This fallback is fully opaque so the card can never
    // wash out, animated only in its sheen layer.
    private static let emerald = Color(.sRGB, red: 0x21 / 255, green: 0x97 / 255, blue: 0x79 / 255)
    private static let jade = Color(.sRGB, red: 0x39 / 255, green: 0x9D / 255, blue: 0x89 / 255)
    private static let sapphire = Color(.sRGB, red: 0x2B / 255, green: 0x51 / 255, blue: 0xAA / 255)
    private static let deepBlue = Color(.sRGB, red: 0x28 / 255, green: 0x62 / 255, blue: 0xAE / 255)
    private static let violet = Color(.sRGB, red: 0x2E / 255, green: 0x19 / 255, blue: 0x79 / 255)
    private static let plum = Color(.sRGB, red: 0x50 / 255, green: 0x26 / 255, blue: 0x95 / 255)

    var body: some View {
        // Static layers live outside the TimelineView: only the
        // sheen opacity animates, so the five gradients are not
        // rebuilt/diffed on every 30fps tick while scrolling.
        ZStack {
                // Opaque base: emerald -> sapphire -> violet diagonal flow,
                // matching the shader's 16-degree aurora axis.
                LinearGradient(
                    stops: [
                        .init(color: Self.jade, location: 0),
                        .init(color: Self.emerald, location: 0.28),
                        .init(color: Self.deepBlue, location: 0.55),
                        .init(color: Self.sapphire, location: 0.78),
                        .init(color: Self.violet, location: 1)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                // Fan leaves: soft radial pools echoing the shader's
                // overlapping circular leaf layers.
                RadialGradient(
                    colors: [Self.plum.opacity(0.85), Self.plum.opacity(0)],
                    center: UnitPoint(x: 0.85, y: 0.08),
                    startRadius: 0,
                    endRadius: 240
                )
                RadialGradient(
                    colors: [Self.jade.opacity(0.75), Self.jade.opacity(0)],
                    center: UnitPoint(x: 0.05, y: 0.55),
                    startRadius: 0,
                    endRadius: 220
                )
                RadialGradient(
                    colors: [Self.violet.opacity(0.9), Self.violet.opacity(0)],
                    center: UnitPoint(x: 0.25, y: 1.05),
                    startRadius: 0,
                    endRadius: 260
                )
                // Animated sheen only; never the sole fill.
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !runs)) { tick in
                    let seconds = clock.elapsed(at: tick.date) * Self.playbackRate
                    let phase = reduceMotion ? 0 : seconds.truncatingRemainder(dividingBy: 11.06)
                    LinearGradient(
                        colors: [.white.opacity(0.28), .white.opacity(0.04), .white.opacity(0.18)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .opacity(0.65 + 0.35 * sin(phase))
                }
            }
        .onAppear { clock.setActive(runs) }
        .onChangeCompat(of: runs) { _, active in clock.setActive(active) }
        .onDisappear { clock.setActive(false) }
        .accessibilityHidden(true)
    }
}
