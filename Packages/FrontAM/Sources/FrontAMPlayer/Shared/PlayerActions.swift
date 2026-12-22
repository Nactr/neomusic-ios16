// Source: NeoDizzy / MeloX-derived song menu presentation (GPL-3.0).
import Combine
import FrontAMCore
import SwiftUI
import UIKit

public struct PlayerAudioQuality: Equatable, Sendable {
    public enum Kind: Sendable {
        case standard, high, lossless, hiRes, localFile
    }

    public let title: String
    public var detail: String? = nil
    public var kind: Kind

    public init(title: String, detail: String? = nil, kind: Kind) {
        self.title = title; self.detail = detail; self.kind = kind
    }

    public var isLocalFormat: Bool { kind == .localFile }

}

@MainActor struct SongMenuConfiguration {
    var primary: [SongRowAction]
    let secondary: [SongRowAction]
    var artistTitle: String
    var artists: [SongRowAction]
    var extras: [SongRowAction]

    var nativeItems: [UIMenuElement] {
        func action(_ item: SongRowAction) -> UIAction {
            UIAction(title: item.title, image: UIImage(systemName: item.systemImage),
                     attributes: item.disabled ? [.disabled] : item.role == .destructive ? [.destructive] : []) { _ in item.perform() }
        }
        let quick = UIMenu(options: .displayInline, children: primary.map(action))
        quick.preferredElementSize = .medium
        var navigation: [UIMenuElement] = secondary.map(action)
        if artists.count == 1, let artist = artists.first {
            navigation.append(UIAction(title: artistTitle, image: UIImage(systemName: "music.mic")) { _ in artist.perform() })
        } else if !artists.isEmpty {
            navigation.append(UIMenu(title: artistTitle, image: UIImage(systemName: "music.mic"), children: artists.map(action)))
        }
        var result: [UIMenuElement] = [quick]
        if !navigation.isEmpty { result.append(UIMenu(options: .displayInline, children: navigation)) }
        if !extras.isEmpty { result.append(UIMenu(options: .displayInline, children: extras.map(action))) }
        return result
    }
}

struct ReferenceSongMenuContents: View {
    let configuration: SongMenuConfiguration
    var body: some View {
        ControlGroup {
            ForEach(configuration.primary) { item in action(item) }
        }
        Section {
            ForEach(configuration.secondary) { item in action(item) }
            if configuration.artists.count == 1, let artist = configuration.artists.first {
                Button(configuration.artistTitle, systemImage: "music.mic", action: artist.perform)
            } else if !configuration.artists.isEmpty {
                Menu(configuration.artistTitle, systemImage: "music.mic") {
                    ForEach(configuration.artists) { item in action(item) }
                }
            }
        }
        if !configuration.extras.isEmpty {
            Section { ForEach(configuration.extras) { item in action(item) } }
        }
    }
    private func action(_ item: SongRowAction) -> some View {
        Button(item.title, systemImage: item.systemImage, role: item.role, action: item.perform)
            .disabled(item.disabled)
    }
}

@MainActor public final class PlayerActions: ObservableObject {
    fileprivate let prepareFavoriteFeedback: @MainActor () -> Void
    private let feedbackAction: () -> Void
    private let favoriteLookup: (String) -> Bool
    private let favoriteAction: (String) -> Void
    private let favoriteCompletesSynchronously: ((String) -> Bool)?
    private let playlistAction: (String) -> Void
    private let albumAction: (String) -> Void
    private let artistAction: (String) -> Void
    private let artistLookup: ((String) -> [String])?
    private let namedArtistAction: ((String, String) -> Void)?
    private let notifyAction: (PlayerNotice) -> Void
    private let audioQualityLookup: ((String) -> PlayerAudioQuality?)?
    private let audioQualitySettingsAction: (() -> Void)?
    private var changeCancellable: AnyCancellable?
    private var changeForwardScheduled = false
    public init(isFavorite: @escaping (String) -> Bool, toggleFavorite: @escaping (String) -> Void,
         addToPlaylist: @escaping (String) -> Void, openAlbum: @escaping (String) -> Void,
         openArtist: @escaping (String) -> Void, artistNames: ((String) -> [String])? = nil,
         openNamedArtist: ((String, String) -> Void)? = nil,
         prepareFavoriteFeedback: @escaping @MainActor () -> Void = {},
         feedback: @escaping () -> Void = {},
         notify: @escaping (PlayerNotice) -> Void = { _ in },
         completesFavoriteSynchronously: ((String) -> Bool)? = nil,
         audioQuality: ((String) -> PlayerAudioQuality?)? = nil,
         openAudioQualitySettings: (() -> Void)? = nil,
         // iOS 16: favorite/artist/album lookups read external stores that
         // player views do not observe (the @Observable original tracked
         // those reads). Forwarding the owner's objectWillChange makes
         // FavoriteButton/SongMenuHost re-read isFavorite/artistNames
         // after the underlying library changes, instead of showing a
         // stale star / stale menu until the track changes.
         changePublisher: AnyPublisher<Void, Never>? = nil) {
        artistLookup = artistNames; namedArtistAction = openNamedArtist
        favoriteLookup = isFavorite; favoriteAction = toggleFavorite; favoriteCompletesSynchronously = completesFavoriteSynchronously
        playlistAction = addToPlaylist; albumAction = openAlbum; artistAction = openArtist
        self.prepareFavoriteFeedback = prepareFavoriteFeedback
        feedbackAction = feedback
        notifyAction = notify
        audioQualityLookup = audioQuality
        audioQualitySettingsAction = openAudioQualitySettings
        if let changePublisher {
            changeCancellable = changePublisher.sink { [weak self] in
                Task { @MainActor in
                    guard let self, !self.changeForwardScheduled else { return }
                    self.changeForwardScheduled = true
                    // objectWillChange fires in willSet; defer one hop so
                    // re-reads see the updated store values, and coalesce
                    // bursts into a single invalidation.
                    Task { @MainActor in
                        self.changeForwardScheduled = false
                        self.objectWillChange.send()
                    }
                }
            }
        }
    }
    public func isFavorite(_ track: PlayerTrack) -> Bool { favoriteLookup(track.id) }
    public func addToPlaylist(_ track: PlayerTrack) { playlistAction(track.id) }
    public func openAlbum(_ track: PlayerTrack) { albumAction(track.id) }
    public func audioQuality(for track: PlayerTrack) -> PlayerAudioQuality? { audioQualityLookup?(track.id) }
    public var canOpenAudioQualitySettings: Bool { audioQualitySettingsAction != nil }
    public func openAudioQualitySettings() { audioQualitySettingsAction?() }

    public func artistNames(for track: PlayerTrack) -> [String] {
        if let artistLookup { return artistLookup(track.id) }
        return track.artists.isEmpty ? [] : [track.artists]
    }
    public func openArtist(_ name: String, track: PlayerTrack) {
        if let namedArtistAction { namedArtistAction(track.id, name) } else { artistAction(track.id) }
    }
    public func notify(_ toast: PlayerNotice) { notifyAction(toast) }
    public func toggleFavorite(_ track: PlayerTrack) {
        let removing = isFavorite(track)
        let completesImmediately = favoriteCompletesSynchronously?(track.id) ?? true
        favoriteAction(track.id)
        // Refresh star/menu state even when no changePublisher is wired.
        objectWillChange.send()
        if completesImmediately {
            feedbackAction()
            notify(removing ? .unfavorited : .favorited)
        }
    }
}

@MainActor struct SongRowAction: Identifiable {
    let id: String
    let title: String
    let systemImage: String
    var role: ButtonRole?
    var disabled = false
    let perform: () -> Void
}

extension EnvironmentValues {
    private struct FrontAMEntry_playerHistoryMenuEventKey: EnvironmentKey { static let defaultValue: UUID? = nil }
    var playerHistoryMenuEvent: UUID? {
        get { self[FrontAMEntry_playerHistoryMenuEventKey.self] }
        set { self[FrontAMEntry_playerHistoryMenuEventKey.self] = newValue }
    }
}

public struct MiniPlayerTrackMenuButton: View {
    public let track: PlayerTrack?
    public var iconSize: CGFloat = 16
    public var buttonWidth: CGFloat = 36
    public var buttonHeight: CGFloat = 40
    @FrontAMObservedEnvironment(\.frontAMPlayerActions, publisher: { $0?.frontAMObjectWillChange }) private var actions: PlayerActions?

    public init(track: PlayerTrack?, iconSize: CGFloat = 16, buttonWidth: CGFloat = 36, buttonHeight: CGFloat = 40) {
        self.track = track
        self.iconSize = iconSize
        self.buttonWidth = buttonWidth
        self.buttonHeight = buttonHeight
    }

    public var body: some View {
        if let track, actions != nil {
            SongMenuHost(track: track) { configuration in
                Menu {
                    ReferenceSongMenuContents(configuration: configuration)
                } label: {
                    menuIcon
                }
                .tint(.primary)
                .foregroundStyle(.primary)
                .accessibilityLabel(playerText("更多"))
                .accessibilityIdentifier("mini.more")
            }
        } else {
            menuIcon
                .opacity(0.3)
                .accessibilityHidden(true)
        }
    }

    private var menuIcon: some View {
        Image(systemName: "ellipsis")
            .font(.system(size: iconSize, weight: .semibold))
            .foregroundStyle(.primary)
            .frame(width: buttonWidth, height: buttonHeight)
            .contentShape(Rectangle())
    }
}

struct SongMenuHost<Content: View>: View {
    let track: PlayerTrack
    var play: (() -> Void)? = nil
    var extras: [SongRowAction] = []
    @ViewBuilder let content: (SongMenuConfiguration) -> Content
    @EnvironmentObject private var actions: PlayerActions
    @EnvironmentObject private var player: PlayerState
    @Environment(\.playerHistoryMenuEvent) private var historyEvent
    var body: some View { content(configuration) }
    private func enqueue(next: Bool) {
        if let historyEvent {
            guard player.enqueueHistoryEvent(historyEvent, next: next) else { return }
        } else {
            player.enqueue(track, next: next)
        }
        actions.notify(next ? .playingNext : .addedToQueue)
    }

    private var configuration: SongMenuConfiguration {
        let liked = actions.isFavorite(track)
        var primary: [SongRowAction] = []
        if let play {
            // Queue and history rows supply the action for this particular occurrence.
            primary.append(.init(id: "play", title: "播放", systemImage: "play.fill", perform: play))
        }
        primary.append(.init(id: "favorite", title: liked ? "取消喜欢" : "喜欢", systemImage: "star.fill") { actions.toggleFavorite(track) })
        primary.append(.init(id: "playlist", title: "加入", systemImage: "text.badge.plus") { actions.addToPlaylist(track) })
        let secondary: [SongRowAction] = [
            .init(id: "playNext", title: "下一首播放", systemImage: "text.line.first.and.arrowtriangle.forward") {
                enqueue(next: true)
            },
            .init(id: "playLast", title: "最后播放", systemImage: "text.line.last.and.arrowtriangle.forward") {
                enqueue(next: false)
            },
            .init(id: "album", title: "查看专辑", systemImage: "square.stack") { actions.openAlbum(track) }
        ]
        let artists = actions.artistNames(for: track).enumerated().map { index, name in
            SongRowAction(id: "artist/\(index)", title: name, systemImage: "music.mic") { actions.openArtist(name, track: track) }
        }
        return .init(primary: primary, secondary: secondary, artistTitle: "查看艺人", artists: artists, extras: extras)
    }
}

struct FavoriteButton: View {
    let track: PlayerTrack
    var playerStyle = false
    @EnvironmentObject private var actions: PlayerActions
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.nowPlayingControlScale) private var controlScale
    private var liked: Bool { actions.isFavorite(track) }
    var body: some View {
        if playerStyle {
            Button { actions.toggleFavorite(track) } label: {
                Image(systemName: liked ? "star.fill" : "star")
                    .resizable().scaledToFit()
                    .fontWeight(.medium)
                    .frame(width: 22.5 * controlScale, height: 22.5 * controlScale)
                    .offset(x: -0.333 * controlScale, y: -1 * controlScale)
                    .nowPlayingPrimary()
                    .contentTransitionCompat(.identity)
            }
            .buttonStyle(NowPlayingTransportButtonStyle(
                reducesMotion: reducesMotion,
                diameter: 44 * controlScale,
                showsHighlight: false
            ).preparingFeedback(actions.prepareFavoriteFeedback))
            .accessibilityLabel(liked ? "取消喜欢" : "喜欢")
        } else {
            Button { actions.toggleFavorite(track) } label: {
                Label(liked ? "取消喜欢" : "喜欢", systemImage: "star.fill")
            }
            .accessibilityLabel(liked ? "取消喜欢" : "喜欢")
        }
    }
}
