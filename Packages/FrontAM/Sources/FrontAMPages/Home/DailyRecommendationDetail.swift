import FrontAMCore
import SwiftUI

public struct FeaturedPlaylistDetailStyle {
    public let byline: String
    public let updateCaption: String?
    public let backdrop: AlbumArtworkBackdrop
    public let artistsBackground: Color
    public let headerArtwork: AnyView
    public let heroSquareSize: CGFloat?
    public let usesRelativeUpdateDate: Bool
    public let allowsCollectAndDownload: Bool
    public let featuredRibbonAction: HomeQuickAction?
    public let headerAccessory: AnyView?

    public init(
        byline: String,
        updateCaption: String? = nil,
        backdrop: AlbumArtworkBackdrop,
        artistsBackground: Color,
        headerArtwork: AnyView,
        heroSquareSize: CGFloat? = nil,
        usesRelativeUpdateDate: Bool = true,
        allowsCollectAndDownload: Bool = true,
        featuredRibbonAction: HomeQuickAction? = nil,
        headerAccessory: AnyView? = nil
    ) {
        self.byline = byline
        self.updateCaption = updateCaption
        self.backdrop = backdrop
        self.artistsBackground = artistsBackground
        self.headerArtwork = headerArtwork
        self.heroSquareSize = heroSquareSize
        self.usesRelativeUpdateDate = usesRelativeUpdateDate
        self.allowsCollectAndDownload = allowsCollectAndDownload
        self.featuredRibbonAction = featuredRibbonAction
        self.headerAccessory = headerAccessory
    }
}

extension EnvironmentValues {
    private struct FrontAMEntry_isHotChartDetailKey: EnvironmentKey { static let defaultValue: Bool = false }
    public var isHotChartDetail: Bool {
        get { self[FrontAMEntry_isHotChartDetailKey.self] }
        set { self[FrontAMEntry_isHotChartDetailKey.self] = newValue }
    }

    /// Personalized signature shared by the featured playlist pages.
    private struct FrontAMEntry_dailyRecommendationBylineKey: EnvironmentKey { static let defaultValue: String? = nil }
    public var dailyRecommendationByline: String? {
        get { self[FrontAMEntry_dailyRecommendationBylineKey.self] }
        set { self[FrontAMEntry_dailyRecommendationBylineKey.self] = newValue }
    }

    /// Custom full-bleed editorial style for specialized playlists such as radar mixes.
    private struct FrontAMEntry_featuredPlaylistDetailStyleKey: EnvironmentKey { static var defaultValue: FeaturedPlaylistDetailStyle? { nil } }
    public var featuredPlaylistDetailStyle: FeaturedPlaylistDetailStyle? {
        get { self[FrontAMEntry_featuredPlaylistDetailStyleKey.self] }
        set { self[FrontAMEntry_featuredPlaylistDetailStyleKey.self] = newValue }
    }
}

enum FeaturedArtworkInk {
    // Translucent white, no plusLighter: blend modes force a
    // compositing group against the animated hero backdrop per frame.
    static let color = Color.white.opacity(0.8)
}

extension View {
    func featuredArtworkInk(_ color: Color = FeaturedArtworkInk.color) -> some View {
        foregroundStyle(color)
    }
}

enum DailyRecommendationDate {
    // The recommendation service identifies each edition by its Shanghai calendar day.
    private static let parser: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    static func caption(_ value: String, now: Date = .now) -> String {
        guard let date = parser.date(from: value) else { return pageText("\(value) 更新") }
        return caption(date, now: now)
    }

    static func caption(_ date: Date, now: Date = .now) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = parser.timeZone
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        if days == 0 { return pageText("今天更新") }
        if days == 1 { return pageText("昨天更新") }
        if days > 1 { return pageText("\(days) 天前更新") }
        return pageText("\(parser.string(from: date)) 更新")
    }
}

struct FeaturedSquareHeroArtwork: View {
    let side: CGFloat
    let pageBackground: Color
    let content: AnyView
    @FrontAMObservedEnvironment(\.playlistScrollDistance, publisher: { $0?.frontAMObjectWillChange }) private var scroll
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var lowPower = LowPowerModeMonitor.shared

    var body: some View {
        let metrics = ImmersiveHeaderScrollMetrics(
            scrollDistance: scroll?.distance ?? 0,
            reduceMotion: reduceMotion
        )
        LibraryArtworkSurface(
            content: content.environment(\.nativeArtworkSurfaceEnabled, false),
            cornerRadius: 0,
            isZoomAlignmentTarget: true,
            alignsZoomToFilledSquare: false,
            hostedBackgroundColor: UIColor(pageBackground)
        )
        .frame(width: side, height: side)
        .offset(y: metrics.parallaxOffset)
        // Low Power: no realtime blur over the (possibly animated) hero
        // artwork while scrolling; the opacity fade into the solid page
        // background carries the transition instead. Animation keeps running.
        .blur(radius: lowPower.isEnabled ? 0 : metrics.blurRadius)
        .opacity(metrics.opacity)
        .accessibilityHidden(true)
    }
}

struct FeaturedPlaylistArtwork: View {
    let action: HomeQuickAction
    let backdrop: AlbumArtworkBackdrop
    @Environment(\.scenePhase) private var scenePhase
    @FrontAMObservedEnvironment(\.playlistScrollDistance, publisher: { $0?.frontAMObjectWillChange }) private var scroll
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        LibraryArtworkSurface(content: FeaturedRibbonLayer(action: action, backdrop: backdrop, scroll: scroll, active: scenePhase != .background,
                                                       reduceMotion: reduceMotion),
                              cornerRadius: 0, isZoomAlignmentTarget: true,
                              hostedBackgroundColor: backdrop.uiColor)
            .accessibilityHidden(true)
    }
}

private struct FeaturedRibbonLayer: View {
    let action: HomeQuickAction
    let backdrop: AlbumArtworkBackdrop
    @FrontAMObservedOptionalObject var scroll: PlaylistScrollDistance?
    let active: Bool
    let reduceMotion: Bool
    @ObservedObject private var lowPower = LowPowerModeMonitor.shared

    var body: some View {
        let metrics = ImmersiveHeaderScrollMetrics(scrollDistance: scroll?.distance ?? 0, reduceMotion: reduceMotion)
        HomeRibbonBackdrop(action: action, isActive: active && metrics.opacity > 0)
            .offset(y: metrics.parallaxOffset)
            // Low Power: drop the realtime blur over the animated Metal
            // ribbon (re-blurred every scroll frame); the opacity fade and
            // the backdrop-color gradient overlay below replace it. The
            // ribbon animation itself keeps running.
            .blur(radius: lowPower.isEnabled ? 0 : metrics.blurRadius)
            .opacity(metrics.opacity)
            .overlay {
                LinearGradient(stops: [.init(color: .clear, location: 0.47),
                                       .init(color: backdrop.color.opacity(0.35), location: 0.72),
                                       .init(color: backdrop.color, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .background(backdrop.color)
    }
}

struct DailyFeaturedArtists: View {
    static let backgroundColor = Color(.sRGB, red: 204 / 255, green: 61 / 255, blue: 114 / 255)

    var sectionBackground = Self.backgroundColor
    let artists: [LibraryArtistReference]
    let owner: String?
    let open: OpenLibraryRouteAction
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var showsAll = false

    private var horizontalMargin: CGFloat { sizeClass == .regular ? 28 : 20 }

    private var chevronColor: Color {
        CollectionPagePalette(background: UIColor(sectionBackground), isDark: colorScheme == .dark).iconColor
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { showsAll = true } label: {
                HStack {
                    Text(pageText("精选艺人")).font(.headline)
                    Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(chevronColor)
                }
            }.padding(.horizontal, horizontalMargin)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(artists, id: \.id) { artist in
                        Button { open(.artist(artist.id)) } label: {
                            VStack(spacing: 6) {
                                avatar(artist).frame(width: 104, height: 104)
                                Text(artist.name).font(.subheadline).lineLimit(2)
                            }.frame(width: 104)
                        }
                    }
                }
            }.contentMarginsCompat(.horizontal, horizontalMargin).scrollIndicators(.hidden)
        }
        .padding(.top, 24)
        .padding(.bottom, sizeClass == .regular ? 96 : 24)
        .background(sectionBackground)
        .buttonStyle(.plain)
        .sheet(isPresented: $showsAll) {
            NavigationStack {
                List(artists, id: \.id) { artist in
                    Button {
                        showsAll = false
                        open(.artist(artist.id))
                    } label: {
                        HStack {
                            avatar(artist).frame(width: 44, height: 44)
                            Text(artist.name)
                        }
                    }
                }.navigationTitle(pageText("精选艺人"))
            }
        }
    }

    private func avatar(_ artist: LibraryArtistReference) -> some View {
        ArtistAvatar(source: artist.artwork.map(ArtistAvatarArtwork.portrait) ?? .missing,
                     identity: .catalog(id: artist.id, ownerID: owner))
    }
}
