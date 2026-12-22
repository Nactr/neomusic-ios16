import FrontAMCore
import SwiftUI

@MainActor public final class LibraryCatalog: ObservableObject {
    @Published public var artists: [LibraryArtistItem] = []
    @Published public var artistOwnerID: String?
    @Published public var albums: [LibraryShelfItem] = []
    @Published public var downloadedAlbums: [LibraryShelfItem] = []
    public var cachedAlbumItem: ((String) -> LibraryShelfItem?)?
    public var loadAlbumSongs: ((String) async throws -> [LibrarySongItem])?
    public var loadArtistDetail: ((String) async throws -> ArtistDetail?)?
    public var activeArtistOwner: (() -> String?)?
    public var activeArtistSession: (() -> UUID?)?
    public var actions = CollectionMenuActions()
    public var openSongAlbum: ((LibrarySongItem, @escaping (LibraryRoute) -> Void) -> Void)?
    public var openSongArtist: ((LibrarySongItem, String?, @escaping (LibraryRoute) -> Void) -> Void)?
    public var downloadedOnlineSongID: ((String) -> Int64?)?
    public init() {}
}
