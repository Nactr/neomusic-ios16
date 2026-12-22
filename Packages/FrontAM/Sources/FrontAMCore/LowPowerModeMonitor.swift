import Combine
import Foundation

/// Shared Low Power Mode state for swapping realtime blur/material for
/// static or solid fills. Hero animations keep running in both modes;
/// only the expensive compositing around them changes.
///
/// Views that must react when the user toggles Low Power Mode observe
/// `shared`:
///
///     @ObservedObject private var lowPower = LowPowerModeMonitor.shared
///     ...
///     .blur(radius: lowPower.isEnabled ? 0 : metrics.blurRadius)
///
/// One-shot checks that do not need a re-render on toggle can use
/// `LowPowerModeMonitor.isEnabledNow` directly in a view body.
@MainActor
public final class LowPowerModeMonitor: ObservableObject {
    public static let shared = LowPowerModeMonitor()

    @Published public private(set) var isEnabled: Bool

    private var observer: (any NSObjectProtocol)?

    /// Live system value, readable from any context. Does not subscribe
    /// the caller to changes; observe `shared` for that.
    public nonisolated static var isEnabledNow: Bool {
        ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    public init() {
        isEnabled = ProcessInfo.processInfo.isLowPowerModeEnabled
        observer = NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let enabled = ProcessInfo.processInfo.isLowPowerModeEnabled
                if self.isEnabled != enabled {
                    self.isEnabled = enabled
                }
            }
        }
    }

    isolated deinit {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }
}
