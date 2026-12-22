import SwiftUI

extension EnvironmentValues {
    private struct FrontAMEntry_libraryZoomNamespaceKey: EnvironmentKey { static let defaultValue: Namespace.ID? = nil }
    public var libraryZoomNamespace: Namespace.ID? {
        get { self[FrontAMEntry_libraryZoomNamespaceKey.self] }
        set { self[FrontAMEntry_libraryZoomNamespaceKey.self] = newValue }
    }
}

public extension View {
    // iOS 16: zoom transitions degraded to the classic push animation.
    func libraryZoomSource<ID: Hashable>(_ id: ID, in namespace: Namespace.ID?) -> some View {
        self
    }

    func libraryZoomTransition<ID: Hashable>(_ id: ID, in namespace: Namespace.ID?) -> some View {
        self
    }
}
