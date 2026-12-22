import SwiftUI

public struct FullScreenPlayerView<ArtworkTransition: ViewModifier>: View {
    @ObservedObject private var player: PlayerState
    @ObservedObject private var services: PlayerServices
    private let initialPage: NowPlayingPage
    private let isActive: Bool
    private let onDismiss: (() -> Void)?
    private let artworkTransition: ArtworkTransition
    private let onPresentationColorSchemeChange: ((ColorScheme) -> Void)?

    public init(player: PlayerState, services: PlayerServices, initialPage: NowPlayingPage = .artwork,
                isActive: Bool = true, onDismiss: (() -> Void)? = nil,
                onPresentationColorSchemeChange: ((ColorScheme) -> Void)? = nil,
                artworkTransition: ArtworkTransition) {
        _player = ObservedObject(wrappedValue: player); _services = ObservedObject(wrappedValue: services); self.initialPage = initialPage
        self.isActive = isActive; self.onDismiss = onDismiss; self.artworkTransition = artworkTransition
        self.onPresentationColorSchemeChange = onPresentationColorSchemeChange
    }

    public var body: some View {
        NowPlayingContent(artworkTransition: artworkTransition, initialPage: initialPage,
                          onDismiss: onDismiss, isActive: isActive,
                          onPresentationColorSchemeChange: onPresentationColorSchemeChange)
            .frontAMEnvironment(player)
            .frontAMEnvironment(services)
            .frontAMEnvironment(services.actions)
            .frontAMEnvironment(services.lyrics)
    }
}

extension FullScreenPlayerView where ArtworkTransition == EmptyModifier {
    public init(player: PlayerState, services: PlayerServices, initialPage: NowPlayingPage = .artwork,
                isActive: Bool = true, onDismiss: (() -> Void)? = nil) {
        self.init(player: player, services: services, initialPage: initialPage, isActive: isActive,
                  onDismiss: onDismiss, artworkTransition: EmptyModifier())
    }
}
