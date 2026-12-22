import FrontAMCore
import FrontAMPlayer
import FrontAMPopup
import SwiftUI

struct PlayerPopup: ViewModifier {
    // Plain reference, not @EnvironmentObject: this modifier wraps the
    // whole tab tree and only reads isPlaying/isLoading once when the
    // volume-session task starts (its id does not include them).
    // Observing PlayerState here re-ran this body — and diffed the
    // wrapped tabs — on every playback publish. The popup bar and
    // expanded content observe PlayerState themselves.
    let player: PlayerState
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
                // Full-screen transparent base only positions the toast;
                // it must not swallow touches to the player underneath.
                // The toast overlay added by libraryToasts stays tappable.
                Color.clear.allowsHitTesting(false).libraryToasts(toasts)
                    .environment(\.openLibraryRoute, OpenLibraryRouteAction(handler: openRoute))
            }
        }
    }
}
