import FrontAMCore
import SwiftUI
import UIKit

struct NowPlayingArtistButton: View {
    let track: PlayerTrack
    var interactive = true
    var lineHeight: CGFloat = 26
    var fontSize: CGFloat = 20
    var fontSizeIsScaled = false
    @ScaledMetric private var scaledLineHeight: CGFloat

    init(track: PlayerTrack, interactive: Bool = true, lineHeight: CGFloat = 26,
         fontSize: CGFloat = 20, fontSizeIsScaled: Bool = false) {
        self.track = track
        self.interactive = interactive
        self.lineHeight = lineHeight
        self.fontSize = fontSize
        self.fontSizeIsScaled = fontSizeIsScaled
        _scaledLineHeight = ScaledMetric(wrappedValue: lineHeight, relativeTo: fontSize == 13 ? .footnote : .subheadline)
    }

    private var resolvedLineHeight: CGFloat {
        fontSizeIsScaled || fontSize == 20 ? lineHeight : scaledLineHeight
    }

    // The title row sits directly above the artist row and has no button
    // of its own; extend the artist menu button's hit area upward over
    // the title so tapping the song title opens the same
    // album/artist menu (Apple Music behaviour). Visual layout is
    // unchanged: the button title is clear and only its frame grows.
    private static let titleHitExpansion: CGFloat = 28

    var body: some View {
        if interactive {
            label
                .accessibilityHidden(true)
                .frame(
                    maxWidth: .infinity,
                    minHeight: max(28, resolvedLineHeight),
                    maxHeight: max(28, resolvedLineHeight),
                    alignment: .leading
                )
                .overlay {
                    NowPlayingArtistMenuButton(track: track, lineHeight: resolvedLineHeight)
                        .frame(height: max(28, resolvedLineHeight) + Self.titleHitExpansion)
                        .offset(y: -Self.titleHitExpansion / 2)
                }
        } else {
            label.frame(height: resolvedLineHeight)
        }
    }

    private var label: some View {
        NowPlayingVibrantLabel(text: track.artists, fontSize: fontSize, fontSizeIsScaled: fontSizeIsScaled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .allowsHitTesting(false)
    }
}

struct NowPlayingVibrantLabel: View {
    let text: String
    let fontSize: CGFloat
    var fontSizeIsScaled = false
    var opacity: Double = NowPlayingVisualHierarchy.subtitleOpacity
    @ScaledMetric private var scaledFontSize: CGFloat
    @Environment(\.trackSwipeVibrantEdge) private var trackSwipeEdge

    init(
        text: String,
        fontSize: CGFloat,
        fontSizeIsScaled: Bool = false,
        opacity: Double = NowPlayingVisualHierarchy.subtitleOpacity
    ) {
        self.text = text
        self.fontSize = fontSize
        self.fontSizeIsScaled = fontSizeIsScaled
        self.opacity = opacity
        _scaledFontSize = ScaledMetric(
            wrappedValue: fontSize,
            relativeTo: fontSize == 13 ? .footnote : .subheadline
        )
    }

    private var resolvedFontSize: CGFloat {
        (fontSizeIsScaled || fontSize == 20) ? fontSize : scaledFontSize
    }

    var body: some View {
        Text(text)
            .font(.system(size: resolvedFontSize, weight: .regular))
            .lineLimit(1)
            .truncationMode(.tail)
            .modifier(TrackSwipeVibrantEdgeModifier(edge: trackSwipeEdge))
            .nowPlayingPlusLighter(opacity)
            .accessibilityLabel(text)
            .allowsHitTesting(false)
    }
}

private struct TrackSwipeVibrantEdgeModifier: ViewModifier {
    let edge: TrackSwipeVibrantEdge?

    func body(content: Content) -> some View {
        let active = edge.map { $0.isActive && !$0.isPinned && $0.slotWidth > 1 } ?? false
        let offsetX = active ? ((edge?.motion.value ?? 0) + (edge?.baseOffset ?? 0)) : 0
        let leftStart = -(edge?.insets.leadingBleed ?? 0)
        let fadeInEnd = leftStart + (edge?.insets.leadingFade ?? 0)
        let rightEnd = (edge?.slotWidth ?? 0) + (edge?.insets.trailingBleed ?? 0)
        let fadeOutStart = rightEnd - (edge?.insets.trailingFade ?? 0)
        // iOS 16: shader fade degraded to a linear-gradient mask.
        if active, rightEnd > 0 {
            content.mask {
                LinearGradient(stops: [
                    .init(color: .clear, location: min(max((leftStart - offsetX) / rightEnd, 0), 1)),
                    .init(color: .black, location: min(max((fadeInEnd - offsetX) / rightEnd, 0), 1)),
                    .init(color: .black, location: min(max((fadeOutStart - offsetX) / rightEnd, 0), 1)),
                    .init(color: .clear, location: 1),
                ], startPoint: .leading, endPoint: .trailing)
            }
        } else {
            content
        }
    }
}

private struct NowPlayingArtistMenuButton: UIViewRepresentable {
    @FrontAMObservedEnvironment(\.frontAMNowPlayingGeometry, publisher: { $0?.frontAMObjectWillChange }) private var geometry: NowPlayingGeometry?
    let track: PlayerTrack
    let lineHeight: CGFloat
    @EnvironmentObject private var actions: PlayerActions

    func makeCoordinator() -> PlayerArtistMenuController { PlayerArtistMenuController() }

    func makeUIView(context: Context) -> ExpandedHitTestArtistButton {
        let button = ExpandedHitTestArtistButton(type: .system)
        button.contentHorizontalAlignment = .leading
        button.titleLabel?.font = .systemFont(ofSize: 20)
        button.titleLabel?.lineBreakMode = .byTruncatingTail
        button.setTitleColor(.clear, for: .normal)
        button.accessibilityHint = String(localized: "打开歌曲位置菜单")
        configure(button, coordinator: context.coordinator)
        return button
    }

    func updateUIView(_ button: ExpandedHitTestArtistButton, context: Context) {
        button.geometry = geometry
        configure(button, coordinator: context.coordinator)
    }

    private func configure(_ button: UIButton, coordinator: PlayerArtistMenuController) {
        let changed = coordinator.bind(track: track, actions: actions)
        // Rebuild when the menu content changes, not only when the track
        // changes: destinations/album can arrive after first render
        // (catalog/library still loading), and the previous early return
        // left button.menu == nil for the whole track, so tapping the
        // title/artist did nothing.
        let signature = coordinator.menuSignature()
        guard changed || !coordinator.hasConfiguredButton
                || signature != coordinator.configuredMenuSignature else { return }
        if changed {
            button.contextMenuInteraction?.dismissMenu()
        }
        button.setTitle(track.artists, for: .normal)
        button.accessibilityLabel = track.artists
        button.isEnabled = !track.artists.isEmpty
        coordinator.hasConfiguredButton = true
        coordinator.configuredMenuSignature = signature
        button.menu = coordinator.menu()
        button.showsMenuAsPrimaryAction = true
        button.preferredMenuElementOrder = .fixed
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: ExpandedHitTestArtistButton, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? uiView.intrinsicContentSize.width,
               height: max(max(28, lineHeight), proposal.height ?? 0))
    }

    static func dismantleUIView(_ uiView: ExpandedHitTestArtistButton, coordinator: PlayerArtistMenuController) {
        coordinator.cancel()
    }
}

private final class ExpandedHitTestArtistButton: PlayerBackdropMenuButton {
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let verticalExpansion = max(0, (44 - bounds.height) / 2)
        return bounds.insetBy(dx: 0, dy: -verticalExpansion).contains(point)
    }
}

@MainActor final class PlayerArtistMenuController {
    private var track: PlayerTrack?
    private weak var actions: PlayerActions?
    var hasConfiguredButton = false
    var configuredMenuSignature: String?

    @discardableResult
    func bind(track: PlayerTrack?, actions: PlayerActions) -> Bool {
        let changed = self.track != track || self.actions !== actions
        self.track = track
        self.actions = actions
        return changed
    }

    func cancel() {}

    func destinations() -> [String] {
        guard let track, !track.artists.isEmpty else { return [] }
        let names = actions?.artistNames(for: track) ?? []
        // Fall back to the displayed artist text so the menu always has
        // an artist entry (and therefore opens) even when the lookup
        // cannot resolve the track yet; openArtist re-resolves by name.
        return names.isEmpty ? [track.artists] : names
    }

    func menuSignature() -> String {
        guard let track else { return "" }
        return ([track.albumTitle] + destinations()).joined(separator: "\u{1}")
    }

    func menu() -> UIMenu? {
        guard let track else { return nil }
        var items: [UIMenuElement] = []
        if !track.albumTitle.isEmpty {
            items.append(UIAction(title: String(localized: "前往专辑"), subtitle: track.albumTitle,
                                  image: UIImage(systemName: "square.stack")) { [weak self] _ in
                if let self, let track = self.track { self.actions?.openAlbum(track) }
            })
        }
        items.append(contentsOf: destinations().map { destination in
            UIAction(title: String(localized: "前往艺人"), subtitle: destination,
                     image: UIImage(systemName: "music.mic")) { [weak self] _ in
                if let self, let track = self.track { self.actions?.openArtist(destination, track: track) }
            }
        })
        return items.isEmpty ? nil : UIMenu(children: items)
    }

    func action(for button: UIButton) -> UIMenuElement? {
        let destinations = destinations()
        guard !destinations.isEmpty else { return nil }
        if destinations.count == 1, let only = destinations.first {
            return UIAction(title: String(localized: "查看艺术家"), image: UIImage(systemName: "music.mic")) { [weak self] _ in
                if let self, let track = self.track { self.actions?.openArtist(only, track: track) }
            }
        }
        return UIMenu(title: String(localized: "查看艺术家"), image: UIImage(systemName: "music.mic"),
                      children: destinations.map { destination in
            UIAction(title: destination, image: UIImage(systemName: "music.mic")) { [weak self] _ in
                if let self, let track = self.track { self.actions?.openArtist(destination, track: track) }
            }
        })
    }
}
