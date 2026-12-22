# NeoMusic iOS 16 移植说明（Phase 1）

基线：`19791b8`（iOS 27 / Xcode 27 工程），目标 iOS 16.0 / Xcode 26.6（CI `macos-26`），
优先真机 iPhone SE3 能编译能跑。Marie 已批准激进降级：glass→material、zoom→fade、
paging/scroll-target→普通滚动、sheet sizing→默认。GPL-3.0 `LICENSE` 保留未动。
`Packages/FrontAM` 已 vendoring 并完成 iOS 16 移植（见下「FrontAM 侧」）。

## 决策

1. **@Observable → ObservableObject + @Published**（不用 Observation backport 库）。
   28 个 @Observable 类（25 文件）全部转换；存储属性加 @Published（256 处），
   @ObservationIgnored 属性（385 处）去掉属性、不加 @Published（321 处为存储属性，
   其余在 let/weak/计算属性上）。计算属性 117 处经脚本分类跳过（清单已人工扫过）。
2. **视图持有方**：View/ViewModifier 内 `let model: <Observable 类型>` → `@ObservedObject var`
   （25 处，含 3 处 `container: AppContainer = .shared`）；`@State` 持模型 → `@StateObject`
   （7 处，含 3 处 init 里 `State(initialValue:)` → `StateObject(wrappedValue:)`）；
   `@Bindable`（3 处属性）→ `@ObservedObject`；1 处 body 内本地 `@Bindable var model`
   抽成 `AutoMixSection` 子视图用 @ObservedObject（$model 绑定保留）。
3. **Environment 注入**：非可选读 `@Environment(Type.self)`（10 处）→ `@EnvironmentObject`；
   可选读（3 处：NeteaseAccount×2、PlaylistLibrary×1）→ 自定义 EnvironmentKey
   `\.compatNeteaseAccount` / `\.compatPlaylistLibrary`；注入侧统一走
   `.compatEnvironment(_:)`，同时写 key 和 environmentObject，两种读法都满足。
   `environment[Type.self]` 下标读（6 处）→ `environment.compatX`。
   FrontAM 类型 PlayerState/PlayerActions 注入改 `.frontAMEnvironment(...)`（双写 environmentObject + FrontAM env key，AppShell 已对齐）。
4. **withObservationTracking（11 处/6 文件）→ Combine**：`CompatObservation.track`
   订阅相关对象的 `objectWillChange`，主线程延后一跳回调（willSet 语义下拿到变更后值），
   同一 runloop 内的突发合并；回调里重跑原 observe 函数并按当前对象图重新订阅
   （如 `account.music` 被替换）。订阅对象按原 tracking 闭包读取范围手工指定：
   AppRuntime/Artist/WidgetCoordinator: account+music；Home: account+home+music /
   player / playlistLibrary+songLibrary / account+home+player；Search: store / store /
   account+music+downloads+songLibrary；Download: playlistLibrary。
5. **嵌套转发**：`CompatObservation.forward` 把子对象 objectWillChange 转发到父对象，
   弥补 @Observable 细粒度追踪的丢失：NeteaseAccount→5 个子 store；5 个 store→各自
   sessionScope（Music 另加 streamCache）；PlaylistLibrary→presentation；
   SongLibrary→retained/browsing 分区；NowPlayingModel→history；
   HomeMusicIntegration→model/heroDeckModel/detailLibrary；
   SearchMusicIntegration→SearchPageModel；AppContainer 新成为 ObservableObject，
   转发 catalog/songLibrary/playlistLibrary/downloads/收藏集/artistPreferences/pinnedOrder
   （**故意不转发 player/toasts**：高频/仅 overlay，避免资料库整页跟着播放进度重绘）。
6. **手动 ObservationRegistrar**（SongCatalogPartition、SongLibrary.allSongs、
   LibraryDownloads、PlaylistLibrary.recentlyAddedSongs）：entries/visible/favorites、
   songValues/collectionValues 改 @Published 批量赋值（replaceEntries 最终态恒等于
   `next`，单次赋值等价且只发一次通知）；allSongs 两处 withMutation 改显式
   `objectWillChange.send()`；access(keyPath:) 6 处删除。
7. **本地 shim 全部用 Compat 前缀命名**（`NeoMusic/Compat/CompatShims.swift`，已加进
   pbxproj app target Sources）：FrontAMCore 会导出同名 public shim
   （ContentUnavailableView 等），app 侧同名会与 import FrontAMCore 的文件产生歧义，
   所以 app 侧一律改名调用：CompatContentUnavailableView（9 处）、contentMarginsCompat（6）、
   onChangeCompat（18，含 initial: 与零参重载）、scrollTargetLayoutCompat（4）、
   scrollTargetBehaviorCompat（2）、scrollPositionCompat（1）、containerRelativeFrameCompat（1）、
   scrollClipDisabledCompat（3）、listSectionSpacingCompat（1）、presentationSizingCompat（5）、
   CompatMutex（2，NSLock 实现，替代 Synchronization.Mutex）。
   Widget target 不含 Compat 文件，shim 直接内联改写（见降级清单）。
8. **@Entry（3 处）→ 显式 EnvironmentKey**，定义在 CompatShims.swift
   （search/artist/homeMusicIntegration，类型为 app 内集成类）。
9. **isolated deinit（2 处）→ 普通 deinit** + 5 个清理句柄改 `nonisolated(unsafe)`
   （Task/NWPathMonitor 的 cancel、removeObserver 均线程安全）。
10. **NeoMusicApp**：新增 @ObservedObject account/player/libraryRuntime 驱动根视图重算；
    原 Scene 上的 5 个两参 onChange 移到根 View 的 onChangeCompat
    （iOS 16 Scene 无两参 onChange）。副作用：libraryRuntime 在 App init 时即创建
    （原为首次 body 求值时），时序略提前。
11. **工程文件**：project.yml deploymentTarget iOS 16.0、xcodeVersion 26.0、
    FrontAM 改 `path: Packages/FrontAM`（bundle id、App Group、SWIFT_VERSION 6.0 不变）。
    pbxproj 手改（Linux 无 XcodeGen）：IPHONEOS_DEPLOYMENT_TARGET 27.0→16.0（2 处，
    项目级 Debug/Release，各 target 继承）；FrontAM 远程包引用改本地引用
    （复用同一 UUID，5 个 product 依赖 FrontAMCore/Player/Popup/Navigation/Pages 不变）；
    Package.resolved 删除 frontam pin（保留其余 5 个；originHash 已不匹配，
    Xcode/CI resolve 时重算）。scheme `NeoMusic.xcscheme` 存在。
    新增 CompatShims.swift 已手工加 PBXBuildFile/PBXFileReference/组/Sources 四处引用
    （UUID AA16C0DE…B1/F1）；若日后用 XcodeGen 重新生成，project.yml 的 sources
    递归包含 NeoMusic/Compat，无需改 yml。
12. **本地包**：Packages/FFmpegAudio、Packages/AudioTags 的 platforms iOS 17→16。
    AudioTags swift-tools 6.2，Xcode 26.6 可用。FFmpegAudio tools 6.0。
13. **CI**：`.github/workflows/build-ipa.yml` 仿简听：macos-26、xcodebuild
    `-project NeoMusic.xcodeproj -scheme NeoMusic -configuration Release -sdk iphoneos`
    无签名 build、打 Payload/NeoMusic.app 未签名 IPA、build.log、upload-artifact、
    推 orphan `builds` 分支（[skip ci]）、permissions contents: write、
    触发 push main + workflow_dispatch。
    **注意：workflow 文件必须经浏览器加入仓库**（GitHub integration 不能推
    `.github/workflows`）；SPM 依赖在 CI 上从网络 resolve
    （Nuke/LN*/ffmpeg-kit-spm/CXXTagLib），FrontAM/FFmpegAudio/AudioTags 为本地包。

## 降级清单（视觉/行为）

- ContentUnavailableView → Compat 版：VStack 标题+描述+actions，近似系统样式。
- contentMargins → 普通 padding：滚动内容不再滚到 margin 之下，静止布局一致。
- scrollTargetLayout/scrollTargetBehavior(.viewAligned) → 无操作：横向货架无分页吸附。
- scrollPosition(id:) → 无操作：heroScrollID 仍被 onChange 维护，但不驱动滚动偏移。
- containerRelativeFrame → 用 key window 宽度算 frame：全宽容器（首页歌曲列，唯一用法）精确，
  分屏/popover 近似。
- scrollClipDisabled → 无操作：内容按 iOS 16 裁剪到 scroll view 边界。
- listSectionSpacing → 无操作：默认 section 间距。
- presentationSizing(.page) → 无操作：默认 sheet 尺寸。
- ToolbarSpacer（iOS 26，1 处）→ 删除。Button role .close（iOS 26，3 处）→ 去掉 role。
- 形状简写 .rect/.rect(cornerRadius:)/.circle（iOS 17，13 处）→ Rectangle/RoundedRectangle/Circle。
- Widget：containerBackground → background；contentMarginsDisabled 删除（默认 widget 边距，
  封面不再满幅）；widgetRenderingMode/widgetAccentedRenderingMode/widgetAccentable 删除，
  恒全彩渲染。Widget target 保留在 build 内（代码已降级，风险低）；
  若 CI 仍报错，排除方式：pbxproj 移除 NeoMusicWidget 的 Embed 依赖与 target，
  或 project.yml 删 NeoMusicWidget target 后用 XcodeGen 重生成。
- 细粒度观察丢失：@Published 任一属性变化都通知整个对象，视图重绘范围变大；
  可选模型持有方（AppShell.nowPlaying、PlayerPopup.toasts、设置页 downloads?）
  无法 @ObservedObject，靠父视图重绘/子视图观察兜底，个别状态（如播放错误弹窗）
  可能延迟刷新。ArtistMusicIntegration.DetailState 的变更靠同流程的
  catalog/songLibrary 发布带动刷新，未单独转发。
- onChangeCompat 的 previous 值：首次 onAppear 前的变化以 (new,new) 回调；
  initial:true 在 onAppear 时以 (value,value) 回调。

## 依赖 min-OS 证据（2026-12-22 实测 manifest）

| 依赖 | 版本 | manifest platforms | 结论 |
|---|---|---|---|
| ffmpeg-kit-spm | 1.0.1 (tag v1.0.1) | iOS 12 / macOS 10.15 / tvOS 11 | 见下 |
| CXXTagLib | 2.3.2 | 无 platforms（tools 5.6，源码包） | 源码编译，默认部署目标 ≤16，无碍 |
| Nuke | 13.2.0 | iOS 15 | OK |
| LNSwiftUIUtils | 1.1.5 | iOS 14 | OK |
| LNSystemMarqueeLabel | 0.1.2 | iOS 13 | OK |

ffmpeg-kit-spm 是 binary XCFramework（release zip）。下载了最小的
libswresample.xcframework.zip（959 KB）解析 Mach-O：iOS arm64 slice
LC_BUILD_VERSION minos **12.1**、arm64e slice minos **14.0**，SDK 18.5。
其余三个（libavcodec 81.6 MB / libavformat 21.9 MB / libavutil 3.2 MB）未下载，
同一次构建产物，minos 应一致——**未逐一验证**，CI 链接时若有
"built for newer iOS version" 警告/错误再处理。备选方案（按代价排序）：
忽略链接警告（minos 12.1 时不存在）；用 ffmpeg-kit 源码以 iOS 16 重编；
砍本地 FLAC 解码路径改 AVFoundation-only。

## 对 FrontAM 移植的契约假设（app 侧已按此改完，FrontAM 侧需满足）

1. PlayerState、PlayerActions、LibraryToastCenter、HomeContentModel、SearchPageModel、
   LibraryCatalog 为 ObservableObject（app 侧 @ObservedObject/转发其 objectWillChange）。
2. PlayerPlaybackSource 协议不再要求 Observation 的 Observable
   （app 侧 NeoMusicPlaybackSource 已是 ObservableObject）。
3. 以下 EnvironmentValues key 名称与类型不变（@Entry 改显式 key 时保持）：
   songMenuActions、collectionMenuActions、libraryToastCenter、libraryDownloads、
   artworkLoadAction、openLibraryRoute、closeLibraryDetail、libraryNavigationPreview、
   libraryZoomNamespace、libraryRouteDestination、libraryNavigationChrome、
   immersiveCollectionDetailEnabled、playlistSignInPage、featuredPlaylistDetailStyle、
   nativeArtworkSurfaceEnabled、musicPickerSource、songPlaybackIndicatorsActive、
   isHotChartDetail、dailyRecommendationByline、frontAMSidebarVisible、
   frontAMPageToolbarAccessory、frontAMLinkedPlaylistProvider、
   frontAMPlaylistEditorInitialText、frontAMViewEvent、songRowPlayback。
4. PlayerState/PlayerActions 由 app 以 `.frontAMEnvironment(...)` 注入（已改 AppShell 两处）。
5. FrontAMCore 的 public shim 与 app 侧 Compat* 命名不冲突（已避让）。

## 剩余编译风险

1. **.icon AppIcon**（Icon Composer 格式，`NeoMusic/Resources/AppIcons/NeoMusicIcon.icon`，
   ASSETCATALOG_COMPILER_APPICON_NAME=NeoMusicIcon）：Xcode 26.6 能编译 .icon，
   但 deployment target 16 时 actool 可能警告或报错——**未验证，CI 第一轮重点看**。
   兜底：仓库已有 `AccountAssets.xcassets/NeoMusicAppIcon.imageset`
   （icon-light/dark.png），可改 ASSETCATALOG_COMPILER_APPICON_NAME 指向传统
   appiconset（需补 Contents.json 的 appiconset 条目）或从 Resources 移除 .icon。
   本次未删任何资产。CADisableMinimumFrameDurationOnPhone plist key 在 iOS 16 无碍（忽略）。
2. FrontAM 契约假设（上节）任一不成立都会在 app 侧报类型/成员错误。
3. @Published + didSet 组合多处（约 30 处）：Swift 允许，但 didSet 里再改
   @Published 属性会连环发布，个别路径（如 avatarToken）可能多刷一帧。
4. 脚本分类的 117 处计算属性若有误判为存储（@Published 加在计算属性上）会直接报错；
   已人工扫清单，未见可疑。反之误判为计算只影响刷新。
5. `nonisolated(unsafe)` 句柄与普通 deinit：编译应过，语义靠 cancel 线程安全。
6. NeoMusicTests 未改：6 处 withObservationTracking + Mutex/import Observation/Synchronization，
   且部分断言依赖细粒度追踪计数（如 downloadedSnapshotItems 变化不应触发回调），
   objectWillChange 下语义不同，**不是平凡替换**。CI phase1 只 build app scheme，
   不跑测试；测试 target 部署目标随项目级 16.0，单独修时需重写这几处断言。
7. Swift 6 严格并发：ObservableObject 化后 @MainActor 类的 objectWillChange
   跨隔离访问、CompatObservation 的 sink 闭包等，CI 可能报新的并发警告/错误。

## CI 迭代下一步（精确顺序）

1. 经浏览器把 `.github/workflows/build-ipa.yml` 加入仓库（integration 推不了 workflows）。
2. 推 main（或 workflow_dispatch）触发，取 `builds` 分支 build.log。
3. 先看三类错误：① actool/.icon；② FrontAM 契约不符（类型不是 ObservableObject、
   env key 缺失）；③ app 侧残留 post-iOS16 API（grep 清单见下）。
4. 逐轮修到 BUILD_OK，下载 IPA 自签装 SE3，冒烟：启动、资料库、首页货架滚动、
   播放/暂停、歌词、账号页、Widget 添加。
5. 真机确认后再处理：测试 target 重写、.icon 兜底定版、视觉降级逐项回收
   （paging 吸附可用 UIScrollView 包装或 iOS 16 的 scrollTarget 替代方案评估）。

## 验证记录（本地，Linux 无 Xcode）

- 改动文件括号平衡检查：58 个 Swift 文件无不匹配。
- grep 零残留（NeoMusic+NeoMusicWidget）：@Observable、@Entry、import Observation、
  import Synchronization（仅注释提及）。
- 部署目标：pbxproj 两处 16.0，project.yml iOS 16.0，无 27.0 残留。
- 未做：真实编译（等 CI）、真机运行、ffmpeg 其余三个 XCFramework 的 minos 逐一验证。

## FrontAM 侧（vendored，Packages/FrontAM）

- 来源：Fab1e2000/FrontAM @ afec608（= 锁定 0.4.1），340 文件，触碰 111（32.6%）：
  改 107 + 新增 4（FrontAMCompat.swift、FrontAMPlayerEnvironmentCompat.swift、
  FrontAMSpringCompat.swift、FrontAMPlaylistSourceCompat.swift）。LICENSE 为 MIT，
  与 THIRD_PARTY_NOTICES.md 原样保留；个别文件带 GPL-3.0 MeloX 移植注释未动。
- Package.swift platforms iOS 27 → 16.0，tools 6.2、swiftLanguageModes v6 保留。
- 变换计数：@Entry→显式 EnvironmentKey 66；@Observable→ObservableObject 36 类、
  @Published 175；.environment(model)→.frontAMEnvironment 40；
  @Environment(Type.self)→@EnvironmentObject 35；可选模型 @FrontAMObservedEnvironment 49；
  onChangeCompat 66、contentMarginsCompat 20、onGeometryChange 真实现 12；
  .smooth/.spring(duration:bounce:) 动画降级 21；Button role .close/.confirm 移除 6；
  .glassProminent→.borderedProminent 3；Metal shader 全删改渐变 mask；
  MeshGradient→LinearGradient；SwiftUI Spring→FrontAMSpringCompat；
  UIGestureRecognizerRepresentable→宿主视图方案 2；withObservationTracking→Combine；
  Mutex→FrontAMMutex；registerForTraitChanges 加 iOS 17 守卫 + traitCollectionDidChange 回退。
- **FrontAMTabs 重写**：原 777 行基于 iOS 18 UITab/UITabGroup/sidebar，改为经典
  UITabBarController，公共 API 不变；sidebar 永不显示（frontAMSidebarVisible 恒 false），
  group 子项映射到 replacesTopTab，重选 popToRoot。
- Vendor LNPopupController：玻璃路径已有 API_AVAILABLE(ios(26)) 守卫，pre-26 回退
  UIBlurEffectStyleProminent/SystemChromeMaterial；只改 4 个 .mm 的 trait 守卫 + 1 Swift @Entry。
- 协议变更：PlayerPlaybackSource/FrontAMTrackPlayback/FrontAMDownloadSource/
  FrontAMPlaylistSource/AccountPlaylistWriting 改 ObservableObject 约束，
  前四者新增 frontAMObjectWillChange（有默认实现，app 实现方不用写）。
- 依赖审计（实测）：Nuke 13.2 iOS15、LNSwiftUIUtils 1.1.5 iOS14、
  LNSystemMarqueeLabel 0.1.2 iOS13（iOS16 走私有 API swizzle，运行时待验）、
  ffmpeg-kit-spm 1.0.1 iOS12（libavformat/libavutil/libswresample arm64 minos 12.1 实测，
  libavcodec 81.6MB 未直测）、CXXTagLib 2.3.2 源码包无 platforms。全部无需 fork/降版。
- FrontAM 剩余风险：ContentUnavailableView shim 泛型推断、onChangeCompat 重载歧义、
  @FrontAMObservedEnvironment DynamicProperty、existential objectWillChange、
  Swift 6 并发 sink 捕获、#Preview 2 处、若干判定 iOS16 未核实 API
  （.contentShape(.rect)、menuOrder、setContentScrollView 等）。
