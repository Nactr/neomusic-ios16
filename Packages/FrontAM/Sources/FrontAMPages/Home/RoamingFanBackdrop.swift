import FrontAMCore
import SwiftUI

struct RoamingFanBackdrop: View {
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var clock = PausableAnimationClock()
    private static let playbackRate = 0.58

    private var runs: Bool { isActive && !reduceMotion }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: !runs)) { tick in
            let seconds = clock.elapsed(at: tick.date) * Self.playbackRate
            let phase = reduceMotion ? 0 : seconds.truncatingRemainder(dividingBy: 11.06)
            // iOS 16: SwiftUI shaders are unavailable; static fan gradient.
            LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.18), .white.opacity(0.4)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .opacity(0.75 + 0.25 * sin(phase))
        }
        .onAppear { clock.setActive(runs) }
        .onChangeCompat(of: runs) { _, active in clock.setActive(active) }
        .onDisappear { clock.setActive(false) }
        .accessibilityHidden(true)
    }
}
