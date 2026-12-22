import Foundation

@MainActor
final class PlaylistLibraryPresentation: ObservableObject {
    @Published var recentMove: PlaylistLibrary.RecentMove?
    @Published var pendingDeletion: LibraryPlaylistItem?
    @Published var pendingMove: LibraryPlaylistItem?
    @Published var pendingEdit: LibraryPlaylistItem?
    @Published var pendingAddition: PlaylistLibrary.PendingAddition?
}

extension PlaylistLibrary {
    typealias PendingAddition = FrontAMPendingPlaylistAddition
    typealias RecentMove = FrontAMRecentPlaylistMove
}
