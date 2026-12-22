#if DEBUG
import SwiftUI

public struct PlayerPagePreview: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var player: PlayerState
    @ObservedObject private var services: PlayerServices

    public init(player: PlayerState, services: PlayerServices) {
        _player = ObservedObject(wrappedValue: player)
        _services = ObservedObject(wrappedValue: services)
    }

    public var body: some View {
        NowPlayingContent(artworkTransition: EmptyModifier(), onDismiss: { dismiss() })
            .frontAMEnvironment(player)
            .frontAMEnvironment(services.lyrics)
            .frontAMEnvironment(services.actions)
            .frontAMEnvironment(services)
            .preferredColorScheme(.dark)
            .toolbar(.hidden, for: .navigationBar)
    }
}
#endif
