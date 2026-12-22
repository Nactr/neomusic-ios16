import FrontAMCore
import FrontAMNavigation
import SwiftUI

public struct FrontAMPageToolbarAccessory {
    private let makeView: @MainActor () -> AnyView

    public init<Content: View>(@ViewBuilder _ content: @escaping @MainActor () -> Content) {
        makeView = { AnyView(content()) }
    }

    @MainActor func callAsFunction() -> AnyView { makeView() }
}

extension EnvironmentValues {
    private struct FrontAMEntry_frontAMLinkedPlaylistProviderKey: EnvironmentKey { static let defaultValue: String = pageText("在线") }
    public var frontAMLinkedPlaylistProvider: String {
        get { self[FrontAMEntry_frontAMLinkedPlaylistProviderKey.self] }
        set { self[FrontAMEntry_frontAMLinkedPlaylistProviderKey.self] = newValue }
    }
    private struct FrontAMEntry_frontAMPageToolbarAccessoryKey: EnvironmentKey { static var defaultValue: FrontAMPageToolbarAccessory? { nil } }
    public var frontAMPageToolbarAccessory: FrontAMPageToolbarAccessory? {
        get { self[FrontAMEntry_frontAMPageToolbarAccessoryKey.self] }
        set { self[FrontAMEntry_frontAMPageToolbarAccessoryKey.self] = newValue }
    }
}

struct FrontAMPageToolbar: ToolbarContent {
    @Environment(\.frontAMPageToolbarAccessory) private var accessory
    @Environment(\.frontAMSidebarVisible) private var sidebarVisible

    var body: some ToolbarContent {
        if !sidebarVisible, let accessory {
            ToolbarItem(placement: .topBarTrailing) { Color.clear.frame(width: 8, height: 1) }
            ToolbarItem(placement: .topBarTrailing) { accessory() }
        }
    }
}

extension View {
    func libraryRootAccountButton() -> some View { modifier(FrontAMRootToolbar()) }
}

private struct FrontAMRootToolbar: ViewModifier {
    @FrontAMObservedEnvironment(\.libraryNavigationChrome, publisher: { $0?.frontAMObjectWillChange }) private var chrome

    func body(content: Content) -> some View {
        content.toolbar { if chrome?.isRoot == true { FrontAMPageToolbar() } }
    }
}
