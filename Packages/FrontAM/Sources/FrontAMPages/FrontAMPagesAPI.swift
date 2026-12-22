import Foundation
import SwiftUI

public extension EnvironmentValues {
    /// Host name for animated cover wordmarks and playlist attribution.
    private struct FrontAMEntry_musicAppNameKey: EnvironmentKey { static let defaultValue: String = ProcessInfo.processInfo.processName }
    var musicAppName: String {
        get { self[FrontAMEntry_musicAppNameKey.self] }
        set { self[FrontAMEntry_musicAppNameKey.self] = newValue }
    }
}

/// Source-compatible names for the primary FrontAMPages entry points.
public typealias FrontAMLibraryHomeView = LibraryHomeView
public typealias FrontAMHomeFeedView = HomeFeedView
public typealias FrontAMSearchPageView = SearchPageView
public typealias FrontAMSearchCategoryPage = SearchCategoryPage
public typealias FrontAMCollectionDetailView = CollectionDetailView
public typealias FrontAMPlaylistDetailView = PlaylistDetailView
public typealias FrontAMArtistDetailView = ArtistDetailView
public typealias FrontAMTrackItem = LibrarySongItem
public typealias FrontAMShelfItem = LibraryShelfItem
public typealias FrontAMRoute = LibraryRoute
public typealias FrontAMHomeContentModel = HomeContentModel
public typealias FrontAMSearchPageModel = SearchPageModel
