// iOS 16 compatibility shims for the NeoMusic app target.
//
// Everything here uses a `Compat` name on purpose: the vendored FrontAM
// package (Packages/FrontAM) exports its own public shims with the original
// SwiftUI names (ContentUnavailableView, contentMargins, ...), so app-side
// shims with the same names would be ambiguous in files importing FrontAMCore.
//
// Degradation policy (approved): glass -> material, zoom -> fade, paging /
// scroll-target behaviour -> plain scrolling, presentation sizing -> default
// sheet sizing. Compile-and-work on iOS 16 first, visual parity second.

import Combine
import Foundation
import SwiftUI
import UIKit

// MARK: - Synchronization.Mutex (iOS 18) replacement

/// NSLock-based stand-in for `Synchronization.Mutex<Value>`.
final class CompatMutex<Value>: @unchecked Sendable {
    private var value: Value
    private let lock = NSLock()

    init(_ initialValue: Value) {
        value = initialValue
    }

    func withLock<Result>(_ body: (inout Value) throws -> Result) rethrows -> Result {
        lock.lock()
        defer { lock.unlock() }
        return try body(&value)
    }
}

// MARK: - Observation tracking (iOS 17) replacement

/// Combine-based replacement for the `withObservationTracking { ... } onChange:`
/// re-register pattern, plus nested-ObservableObject change forwarding.
///
/// `track` subscribes to the given objects' `objectWillChange` publishers and
/// invokes `onChange` on the main actor after the mutation has landed
/// (`objectWillChange` fires in `willSet`, so delivery is deferred one hop and
/// bursts within a runloop tick are coalesced). Callers re-invoke their
/// observe function from `onChange`, which re-subscribes with the then-current
/// object graph (e.g. `account.music` may have been replaced).
@MainActor
final class CompatObservation {
    private var cancellables: [AnyCancellable] = []
    private var scheduled = false

    func track(_ publishers: [ObservableObjectPublisher?],
               onChange: @escaping @MainActor () -> Void) {
        cancellables = publishers.compactMap { $0 }.map { publisher in
            publisher.sink { [weak self] _ in
                Task { @MainActor in
                    guard let self, !self.scheduled else { return }
                    self.scheduled = true
                    Task { @MainActor in
                        self.scheduled = false
                        onChange()
                    }
                }
            }
        }
    }

    /// Forward child objects' `objectWillChange` to the owner's publisher, so
    /// views observing only the parent still refresh when a nested store
    /// mutates (the fine-grained tracking @Observable provided for free).
    func forward(to owner: ObservableObjectPublisher,
                 from publishers: [ObservableObjectPublisher?]) {
        cancellables = publishers.compactMap { $0 }.map { publisher in
            publisher.sink { _ in owner.send() }
        }
    }
}

// MARK: - Environment keys (@Entry is iOS 18; @Environment(Type.self) is iOS 17)

private struct SearchMusicIntegrationKey: EnvironmentKey {
    static var defaultValue: SearchMusicIntegration? { nil }
}

private struct ArtistMusicIntegrationKey: EnvironmentKey {
    static var defaultValue: ArtistMusicIntegration? { nil }
}

private struct HomeMusicIntegrationKey: EnvironmentKey {
    static var defaultValue: HomeMusicIntegration? { nil }
}

private struct CompatNeteaseAccountKey: EnvironmentKey {
    static var defaultValue: NeteaseAccount? { nil }
}

private struct CompatPlaylistLibraryKey: EnvironmentKey {
    static var defaultValue: PlaylistLibrary? { nil }
}

extension EnvironmentValues {
    var searchMusicIntegration: SearchMusicIntegration? {
        get { self[SearchMusicIntegrationKey.self] }
        set { self[SearchMusicIntegrationKey.self] = newValue }
    }

    var artistMusicIntegration: ArtistMusicIntegration? {
        get { self[ArtistMusicIntegrationKey.self] }
        set { self[ArtistMusicIntegrationKey.self] = newValue }
    }

    var homeMusicIntegration: HomeMusicIntegration? {
        get { self[HomeMusicIntegrationKey.self] }
        set { self[HomeMusicIntegrationKey.self] = newValue }
    }

    /// Optional-read counterpart of `@EnvironmentObject var account: NeteaseAccount`.
    var compatNeteaseAccount: NeteaseAccount? {
        get { self[CompatNeteaseAccountKey.self] }
        set { self[CompatNeteaseAccountKey.self] = newValue }
    }

    /// Optional-read counterpart of `@EnvironmentObject var library: PlaylistLibrary`.
    var compatPlaylistLibrary: PlaylistLibrary? {
        get { self[CompatPlaylistLibraryKey.self] }
        set { self[CompatPlaylistLibraryKey.self] = newValue }
    }
}

private struct CompatAccountEnvironment: ViewModifier {
    let account: NeteaseAccount?

    func body(content: Content) -> some View {
        if let account {
            content
                .environment(\.compatNeteaseAccount, account)
                .environmentObject(account)
        } else {
            content.environment(\.compatNeteaseAccount, nil)
        }
    }
}

private struct CompatPlaylistLibraryEnvironment: ViewModifier {
    let library: PlaylistLibrary?

    func body(content: Content) -> some View {
        if let library {
            content
                .environment(\.compatPlaylistLibrary, library)
                .environmentObject(library)
        } else {
            content.environment(\.compatPlaylistLibrary, nil)
        }
    }
}

extension View {
    /// Injects the account for both `@EnvironmentObject` (non-optional) and
    /// `@Environment(\.compatNeteaseAccount)` (optional) readers.
    func compatEnvironment(_ account: NeteaseAccount?) -> some View {
        modifier(CompatAccountEnvironment(account: account))
    }

    /// Injects the playlist library for both `@EnvironmentObject`
    /// (non-optional) and `@Environment(\.compatPlaylistLibrary)` readers.
    func compatEnvironment(_ library: PlaylistLibrary?) -> some View {
        modifier(CompatPlaylistLibraryEnvironment(library: library))
    }
}

// MARK: - ContentUnavailableView (iOS 17) replacement

struct CompatContentUnavailableView<LabelContent: View, DescriptionContent: View, ActionsContent: View>: View {
    private let label: LabelContent
    private let description: DescriptionContent
    private let actions: ActionsContent

    init(@ViewBuilder label: () -> LabelContent,
         @ViewBuilder description: () -> DescriptionContent,
         @ViewBuilder actions: () -> ActionsContent) {
        self.label = label()
        self.description = description()
        self.actions = actions()
    }

    var body: some View {
        VStack(spacing: 12) {
            label
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)
            description
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            actions
                .padding(.top, 4)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension CompatContentUnavailableView where LabelContent == Label<Text, Image>,
                                             DescriptionContent == Text,
                                             ActionsContent == EmptyView {
    init(_ title: String, systemImage: String, description: Text) {
        self.init {
            Label(title, systemImage: systemImage)
        } description: {
            description
        } actions: {
            EmptyView()
        }
    }
}

extension CompatContentUnavailableView where LabelContent == Label<Text, Image>,
                                             DescriptionContent == EmptyView,
                                             ActionsContent == EmptyView {
    init(_ title: String, systemImage: String) {
        self.init {
            Label(title, systemImage: systemImage)
        } description: {
            EmptyView()
        } actions: {
            EmptyView()
        }
    }
}

// MARK: - View modifier shims

enum CompatContentMarginsPlacement {
    case scrollContent
    case scrollIndicators
}

private struct OnChangeCompatModifier<Value: Equatable>: ViewModifier {
    let value: Value
    let initial: Bool
    let action: (Value, Value) -> Void
    @State private var previous: Value?

    func body(content: Content) -> some View {
        content
            .onChange(of: value) { newValue in
                action(previous ?? newValue, newValue)
                previous = newValue
            }
            .onAppear {
                if previous == nil {
                    previous = value
                    if initial {
                        action(value, value)
                    }
                }
            }
    }
}

extension View {
    /// Two-parameter `onChange(of:initial:)` (iOS 17) replacement.
    func onChangeCompat<Value: Equatable>(of value: Value, initial: Bool = false,
                                          perform action: @escaping (Value, Value) -> Void) -> some View {
        modifier(OnChangeCompatModifier(value: value, initial: initial, action: action))
    }

    /// Zero-parameter `onChange(of:initial:)` (iOS 17) replacement.
    func onChangeCompat<Value: Equatable>(of value: Value, initial: Bool = false,
                                          perform action: @escaping () -> Void) -> some View {
        modifier(OnChangeCompatModifier(value: value, initial: initial) { _, _ in action() })
    }

    /// `contentMargins(_:_:for:)` (iOS 17) approximation: plain padding.
    /// Scroll content no longer scrolls under the margin; acceptable
    /// degradation, keeps the resting layout identical.
    func contentMarginsCompat(_ edges: Edge.Set, _ length: CGFloat?,
                              for placement: CompatContentMarginsPlacement) -> some View {
        padding(edges, length ?? 0)
    }

    /// `scrollTargetLayout()` (iOS 17): no-op, plain scrolling.
    func scrollTargetLayoutCompat() -> some View { self }

    /// `scrollTargetBehavior(.viewAligned)` (iOS 17): no-op, no paging snap.
    func scrollTargetBehaviorCompat() -> some View { self }

    /// `scrollPosition(id:anchor:)` (iOS 17): no-op. The bound ID is still
    /// maintained by callers, it just no longer drives the scroll offset.
    func scrollPositionCompat<ID: Hashable>(id: Binding<ID?>, anchor: UnitPoint? = nil) -> some View { self }

    /// `scrollClipDisabled()` (iOS 17): no-op, content clips to the scroll
    /// view bounds as on iOS 16.
    func scrollClipDisabledCompat() -> some View { self }

    /// `listSectionSpacing(_:)` (iOS 17): no-op, default section spacing.
    func listSectionSpacingCompat(_ spacing: CGFloat) -> some View { self }

    /// `presentationSizing(.page)` (iOS 18): no-op, default sheet sizing.
    func presentationSizingCompat() -> some View { self }

    /// `containerRelativeFrame(_:alignment:_:)` (iOS 17) approximation using
    /// the key window width. Exact for full-width containers (the only use:
    /// home song columns); approximate in split view / popovers.
    func containerRelativeFrameCompat(_ axes: Axis.Set, alignment: Alignment = .center,
                                      _ length: @escaping (CGFloat, Axis.Set) -> CGFloat) -> some View {
        let containerWidth = MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes
                .compactMap { ($0 as? UIWindowScene)?.keyWindow?.bounds.width }
                .first ?? UIScreen.main.bounds.width
        }
        return frame(width: axes.contains(.horizontal) ? length(containerWidth, .horizontal) : nil,
                     height: axes.contains(.vertical) ? length(containerWidth, .vertical) : nil,
                     alignment: alignment)
    }
}
