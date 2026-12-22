// iOS 16 replacement for @Observable environment injection
// (`View.environment(_:)` / `@Environment(Type.self)`, iOS 17).
// Non-optional models are injected as environment objects; the same instance
// is also stored under an optional key so optional consumers keep working.
import FrontAMCore
import SwiftUI

private struct FrontAMPlayerStateKey: EnvironmentKey {
    static let defaultValue: PlayerState? = nil
}

private struct FrontAMPlayerActionsKey: EnvironmentKey {
    static let defaultValue: PlayerActions? = nil
}

private struct FrontAMPlayerServicesKey: EnvironmentKey {
    static let defaultValue: PlayerServices? = nil
}

private struct FrontAMPlayerLyricsSourceKey: EnvironmentKey {
    static let defaultValue: PlayerLyricsSource? = nil
}

private struct FrontAMNowPlayingGeometryKey: EnvironmentKey {
    // Computed: NowPlayingGeometry is not Sendable, so a stored static
    // defaultValue is rejected under strict concurrency.
    static var defaultValue: NowPlayingGeometry? { nil }
}

private struct FrontAMNowPlayingProgressInteractionKey: EnvironmentKey {
    // Computed for the same non-Sendable reason as the geometry key above.
    static var defaultValue: NowPlayingProgressInteraction? { nil }
}

public extension EnvironmentValues {
    var frontAMPlayerState: PlayerState? {
        get { self[FrontAMPlayerStateKey.self] }
        set { self[FrontAMPlayerStateKey.self] = newValue }
    }

    var frontAMPlayerActions: PlayerActions? {
        get { self[FrontAMPlayerActionsKey.self] }
        set { self[FrontAMPlayerActionsKey.self] = newValue }
    }

    var frontAMPlayerServices: PlayerServices? {
        get { self[FrontAMPlayerServicesKey.self] }
        set { self[FrontAMPlayerServicesKey.self] = newValue }
    }

    var frontAMPlayerLyricsSource: PlayerLyricsSource? {
        get { self[FrontAMPlayerLyricsSourceKey.self] }
        set { self[FrontAMPlayerLyricsSourceKey.self] = newValue }
    }

}

extension EnvironmentValues {
    var frontAMNowPlayingGeometry: NowPlayingGeometry? {
        get { self[FrontAMNowPlayingGeometryKey.self] }
        set { self[FrontAMNowPlayingGeometryKey.self] = newValue }
    }

    var frontAMNowPlayingProgressInteraction: NowPlayingProgressInteraction? {
        get { self[FrontAMNowPlayingProgressInteractionKey.self] }
        set { self[FrontAMNowPlayingProgressInteractionKey.self] = newValue }
    }
}

public extension View {
    @ViewBuilder
    func frontAMEnvironment(_ player: PlayerState?) -> some View {
        if let player {
            environmentObject(player).environment(\.frontAMPlayerState, player)
        } else {
            environment(\.frontAMPlayerState, nil)
        }
    }

    @ViewBuilder
    func frontAMEnvironment(_ actions: PlayerActions?) -> some View {
        if let actions {
            environmentObject(actions).environment(\.frontAMPlayerActions, actions)
        } else {
            environment(\.frontAMPlayerActions, nil)
        }
    }

    @ViewBuilder
    func frontAMEnvironment(_ services: PlayerServices?) -> some View {
        if let services {
            environmentObject(services).environment(\.frontAMPlayerServices, services)
        } else {
            environment(\.frontAMPlayerServices, nil)
        }
    }

    @ViewBuilder
    func frontAMEnvironment(_ lyrics: PlayerLyricsSource?) -> some View {
        if let lyrics {
            environmentObject(lyrics).environment(\.frontAMPlayerLyricsSource, lyrics)
        } else {
            environment(\.frontAMPlayerLyricsSource, nil)
        }
    }

}

extension View {
    @ViewBuilder
    func frontAMEnvironment(_ geometry: NowPlayingGeometry?) -> some View {
        if let geometry {
            environmentObject(geometry).environment(\.frontAMNowPlayingGeometry, geometry)
        } else {
            environment(\.frontAMNowPlayingGeometry, nil)
        }
    }

    @ViewBuilder
    func frontAMEnvironment(_ interaction: NowPlayingProgressInteraction?) -> some View {
        if let interaction {
            environmentObject(interaction).environment(\.frontAMNowPlayingProgressInteraction, interaction)
        } else {
            environment(\.frontAMNowPlayingProgressInteraction, nil)
        }
    }
}
