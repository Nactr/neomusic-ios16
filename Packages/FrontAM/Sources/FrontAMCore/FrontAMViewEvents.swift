import SwiftUI

public struct FrontAMViewEventAction: Sendable {
    private let handler: @MainActor @Sendable (String, String) -> Void

    public init(_ handler: @escaping @MainActor @Sendable (String, String) -> Void = { _, _ in }) {
        self.handler = handler
    }

    @MainActor public func callAsFunction(_ event: String, _ subject: String) {
        handler(event, subject)
    }
}

extension EnvironmentValues {
    private struct FrontAMEntry_frontAMViewEventKey: EnvironmentKey { static let defaultValue: FrontAMViewEventAction = FrontAMViewEventAction() }
    public var frontAMViewEvent: FrontAMViewEventAction {
        get { self[FrontAMEntry_frontAMViewEventKey.self] }
        set { self[FrontAMEntry_frontAMViewEventKey.self] = newValue }
    }
}
