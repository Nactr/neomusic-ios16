// iOS 16 replacement for SwiftUI's `Spring` value type (iOS 17).
import Foundation

struct FrontAMSpringCompat: Equatable, Sendable {
    var mass: Double
    var stiffness: Double
    var damping: Double

    init(mass: Double = 1, stiffness: Double, damping: Double) {
        self.mass = mass > 0 ? mass : 1
        self.stiffness = stiffness > 0 ? stiffness : 1
        self.damping = max(damping, 0)
    }

    init(duration: Double, bounce: Double) {
        let response = max(duration, 0.01)
        let omega = 2 * Double.pi / response
        let ratio = min(max(1 - bounce, 0.05), 2)
        self.init(mass: 1, stiffness: omega * omega, damping: 2 * ratio * omega)
    }

    static func smooth(duration: Double) -> FrontAMSpringCompat {
        FrontAMSpringCompat(duration: duration, bounce: 0)
    }

    private var omega: Double { (stiffness / mass).squareRoot() }
    private var dampingRatio: Double { damping / (2 * (stiffness * mass).squareRoot()) }

    var settlingDuration: TimeInterval {
        let decay = dampingRatio * omega
        guard decay > 0 else { return 5 }
        return min(max(4 / decay, 0.05), 5)
    }

    /// Displacement toward `target` starting from 0 with `initialVelocity`,
    /// matching SwiftUI Spring's `value(target:initialVelocity:time:)`.
    func value(target: CGFloat, initialVelocity: CGFloat, time: TimeInterval) -> CGFloat {
        let t = max(time, 0)
        let y0 = -Double(target)
        let v0 = Double(initialVelocity)
        let w = omega
        let zeta = dampingRatio
        let y: Double
        if zeta < 1 {
            let wd = w * (1 - zeta * zeta).squareRoot()
            let envelope = exp(-zeta * w * t)
            y = envelope * (y0 * cos(wd * t) + ((v0 + zeta * w * y0) / wd) * sin(wd * t))
        } else if zeta == 1 {
            y = exp(-w * t) * (y0 + (v0 + w * y0) * t)
        } else {
            let spread = w * (zeta * zeta - 1).squareRoot()
            let r1 = -zeta * w + spread
            let r2 = -zeta * w - spread
            let a = (v0 - r2 * y0) / (r1 - r2)
            let b = y0 - a
            y = a * exp(r1 * t) + b * exp(r2 * t)
        }
        return CGFloat(Double(target) + y)
    }

    func settlingDuration(target: CGFloat, initialVelocity: CGFloat, epsilon: CGFloat) -> TimeInterval {
        let y0 = abs(Double(target))
        let amplitude = y0 + abs(Double(initialVelocity)) / max(omega, 0.01)
        let threshold = max(Double(epsilon), 0.0001)
        guard amplitude > threshold else { return 0 }
        let decay = dampingRatio < 1 ? dampingRatio * omega : omega * (dampingRatio - (dampingRatio * dampingRatio - 1).squareRoot())
        guard decay > 0 else { return 5 }
        return min(log(amplitude / threshold) / decay, 5)
    }
}
