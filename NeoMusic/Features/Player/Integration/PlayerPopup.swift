import FrontAMCore
import FrontAMPlayer
import FrontAMPopup
import SwiftUI

struct PlayerPopup: ViewModifier {
    @Binding var isPresented: Bool
    let isSuppressed: Bool
    let onClose: () -> Void
    var barColorScheme: ColorScheme? = nil
    var toasts: LibraryToastCenter? = nil
    var openToastRoute: (LibraryRoute) -> Void = { _ in }
    var onPresentationColorSchemeChange: ((ColorScheme) -> Void)? = nil
    @State private var cache = PlayerPresentationCache()
    @Environment(\.artworkLoadAction) private var loadArtwork
    @Environment(\.immersiveCollectionDetailEnabled) private var immersiveModeEnabled
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var player: PlayerState
    @EnvironmentObject private var library: PlayerLyricsController

    private var volumeSessionTaskID: Bool { isPresented && scenePhase == .active }

    func body(content: Content) -> some View {
        content
            .environment(\.songPlaybackIndicatorsActive, !isPresented)
            .task(id: volumeSessionTaskID) {
                guard volumeSessionTaskID, !player.isPlaying, !player.isLoading else { return }
                await LocalPlaybackEngine.prepareVolumeSessionIfNeeded(isPlaying: player.isPlaying)
            }
            .modifier(FrontAMPlayerPopup(
                isPresented: $isPresented,
                isSuppressed: isSuppressed,
                artwork: cache.popupArtwork(loadArtwork),
                barColorScheme: barColorScheme,
                onClose: onClose,
                onContentActivityChange: { active, track in
                    AppLogger.ui.notice("popup.content active=\(active) titleEmpty=\(track.title.isEmpty) cover=\(track.coverURL != nil)")
                }
            ) {
                ArtworkView(artwork: .missing, cornerRadius: 3)
                    .environment(\.nativeArtworkSurfaceEnabled, false)
            } expandedContent: { active, dismiss in
                PlayerNowPlayingHostView(onDismiss: dismiss, isActive: active,
                                         onPresentationColorSchemeChange: onPresentationColorSchemeChange)
                    // Expanded content is hosted by LNPopupUI in a separate
                    // UIHostingController; environment objects/values from
                    // the presenting hierarchy do not cross into it, so
                    // everything PlayerNowPlayingHostView reads must be
                    // re-injected here (actions are injected by
                    // FrontAMPlayerPopup).
                    .environmentObject(player)
                    .environmentObject(library)
                    .environment(\.artworkLoadAction, loadArtwork)
                    .environment(\.immersiveCollectionDetailEnabled, immersiveModeEnabled)
                    .modifier(OptionalPlayerToastModifier(toasts: active ? toasts : nil, openRoute: openToastRoute))
            })
    }
}

private struct OptionalPlayerToastModifier: ViewModifier {
    let toasts: LibraryToastCenter?
    let openRoute: (LibraryRoute) -> Void

    func body(content: Content) -> some View {
        content.overlay {
            if let toasts {
                Color.clear.libraryToasts(toasts)
                    .environment(\.openLibraryRoute, OpenLibraryRouteAction(handler: openRoute))
            }
        }
    }
}
