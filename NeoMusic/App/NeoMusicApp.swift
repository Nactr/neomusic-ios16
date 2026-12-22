import SwiftUI

@main
struct NeoMusicApp: App {
    @UIApplicationDelegateAdaptor(DownloadBackgroundDelegate.self) private var downloadDelegate
    @State private var runtime: AppRuntime
    // iOS 16: no @Observable fine-grained tracking, so observe the models whose
    // values drive the scene-level onChangeCompat handlers below.
    @ObservedObject private var account: NeteaseAccount
    @ObservedObject private var player: NowPlayingModel
    @ObservedObject private var libraryRuntime: LocalLibraryRuntime
    @Environment(\.scenePhase) private var scenePhase
    private var onlineLibrary: OnlineLibraryIntegration { runtime.onlineLibrary }
    private var artists: ArtistMusicIntegration { runtime.artists }
    private var home: HomeMusicIntegration { runtime.home }
    private var search: SearchMusicIntegration { runtime.search }

    init() {
        let interval = PerformanceDiagnostics.begin("AppInitialization")
        defer { PerformanceDiagnostics.end("AppInitialization", interval) }
        Task.detached(priority: .userInitiated) {
            let preparation = PerformanceDiagnostics.begin("ImageCachePreparation")
            defer { PerformanceDiagnostics.end("ImageCachePreparation", preparation) }
            ArtworkImagePipeline.configureMemoryCache()
        }
        let runtime = AppRuntime.shared
        LibraryNetworkAccess.configure(isOffline: { [music = runtime.account.music] in music?.isOffline == true },
                                       toasts: runtime.container.toasts)
        _runtime = State(initialValue: runtime)
        _account = ObservedObject(wrappedValue: runtime.account)
        _player = ObservedObject(wrappedValue: runtime.container.player)
        _libraryRuntime = ObservedObject(wrappedValue: runtime.container.runtime)
        #if DEBUG
        if !DebugLaunchRouter.isPreviewLaunch { runtime.start() }
        #else
        runtime.start()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG
                if DebugLaunchRouter.isPreviewLaunch {
                    DebugLaunchRouter.previewRoot(account: account)
                        .compatEnvironment(runtime.container.playlistLibrary)
                } else {
                    libraryApp
                }
                #else
                libraryApp
                #endif
            }
            // Scene has no two-parameter onChange on iOS 16; these live on the
            // root view instead (values re-evaluated via @ObservedObject above).
            .onChangeCompat(of: account.restoredPlaybackIdentity) { _, _ in runtime.completeRestoredPlayback() }
            .onChangeCompat(of: account.profile?.userID) { _, _ in
                if runtime.startupTask != nil { runtime.downloads.scheduleMetadataPublication() }
            }
            .onChangeCompat(of: libraryRuntime.hasRestoredPlayback) { _, _ in runtime.completeRestoredPlayback() }
            .onChangeCompat(of: player.hasCurrent) { _, _ in runtime.completeRestoredPlayback() }
            .onChangeCompat(of: scenePhase) { previous, phase in runtime.sceneDidChange(from: previous, to: phase) }
        }
        .commands {
            CommandMenu("控制") {
                let player = runtime.container.player
                Button(player.isPlaying ? "暂停" : "播放") {
                    player.togglePlayback()
                }
                .keyboardShortcut(.space, modifiers: [])
                .disabled(!player.hasCurrent)

                Button("下一首") {
                    player.skipForward()
                }
                .keyboardShortcut(.rightArrow, modifiers: .command)
                .disabled(!player.canSkipForward)

                Button("上一首") {
                    player.skipBackward()
                }
                .keyboardShortcut(.leftArrow, modifiers: .command)
                .disabled(!player.hasCurrent)

                Divider()

                Button(player.isShuffled ? "关闭随机播放" : "随机播放") {
                    player.isShuffled.toggle()
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(!player.hasCurrent)

                Button("切换循环模式") {
                    player.cycleRepeat()
                }
                .keyboardShortcut("r", modifiers: [.command, .option])
                .disabled(!player.hasCurrent)

                Divider()

                Button("显示或隐藏正在播放") {
                    NotificationCenter.default.post(name: .neoMusicToggleNowPlaying, object: nil)
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])
                .disabled(!player.hasCurrent)
            }
            CommandGroup(after: .sidebar) {
                Button("主页") {
                    NotificationCenter.default.post(name: .neoMusicSelectTab, object: AppTab.home)
                }
                .keyboardShortcut("1", modifiers: .command)

                Button("资料库") {
                    NotificationCenter.default.post(name: .neoMusicSelectTab, object: AppTab.library)
                }
                .keyboardShortcut("2", modifiers: .command)

                Button("喜爱歌曲") {
                    NotificationCenter.default.post(name: .neoMusicSelectTab, object: AppTab.favorites)
                }
                .keyboardShortcut("3", modifiers: .command)

                Button("搜索") {
                    NotificationCenter.default.post(name: .neoMusicFocusSearch, object: nil)
                }
                .keyboardShortcut("f", modifiers: .command)
            }
        }
    }

    private var libraryApp: some View {
        runtime.container.app
            .overlay { LaunchReveal() }
            .compatEnvironment(account)
            .environment(\.homeMusicIntegration, home)
            .environment(\.artistMusicIntegration, artists)
            .environment(\.searchMusicIntegration, search)
            .environment(\.artworkLoadAction, runtime.artworkLoadAction)
    }
}

extension Notification.Name {
    static let neoMusicSelectTab = Notification.Name("NeoMusic.SelectTab")
    static let neoMusicFocusSearch = Notification.Name("NeoMusic.FocusSearch")
    static let neoMusicToggleNowPlaying = Notification.Name("NeoMusic.ToggleNowPlaying")
}
