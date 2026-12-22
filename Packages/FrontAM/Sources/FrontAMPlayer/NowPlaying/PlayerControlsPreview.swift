#if DEBUG
import SwiftUI
public struct PlayerControlsPreview: View {
    @ObservedObject var player: PlayerState
    let song: PlayerTrack
    @ObservedObject var actions: PlayerActions
    public init(player: PlayerState, song: PlayerTrack, actions: PlayerActions) {
        _player = ObservedObject(wrappedValue: player); self.song = song; _actions = ObservedObject(wrappedValue: actions)
    }
    public var body: some View {
        ZStack {
            Color(white: 0.12).ignoresSafeArea()
            VStack(spacing: 48) {
                NowPlayingProgressControl(song: song)
                    .padding(.horizontal, 32)
                NowPlayingVolumeControl()
            }
        }
        .frontAMEnvironment(player)
        .frontAMEnvironment(actions)
        .preferredColorScheme(.dark)
    }
}

#endif
