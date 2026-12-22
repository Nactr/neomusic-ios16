// iOS 16 compatibility shims for the NeoMusic app target.
//
// Everything here uses a `Compat` name on purpose: the vendored FrontAM
// package (Packages/FrontAM) exports its own public shims with the original
// SwiftUI names (ContentUnavailableView, contentMargins, ...), so app-side
// shims with the same names would be ambiguous in files importing FrontAMCore.
//
// FrontAMCore is re-exported app-wide (`@_exported import` in
// NeoMusic/App/FeatureModules.swift), so where FrontAMCore already provides
// an equivalent shim — onChangeCompat, contentMarginsCompat,
// scrollTargetLayoutCompat, scrollPositionCompat, scrollClipDisabledCompat —
// the app target deliberately does not redefine it; call sites resolve to
// the FrontAMCore version. Only shims FrontAMCore lacks (or whose app-side
// signature/semantics differ, e.g. the no-argument scrollTargetBehaviorCompat
// and the key-window-based containerRelativeFrameCompat) live below.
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

    private var forwardScheduled = false

    /// Forward child objects' `objectWillChange` to the owner's publisher, so
    /// views observing only the parent still refresh when a nested store
    /// mutates (the fine-grained tracking @Observable provided for free).
    ///
    /// Sends are coalesced to one per main-runloop turn: a store writing
    /// several @Published properties (or nested forwarding chains, e.g.
    /// streamCache -> music store -> account -> AppShell) used to multiply
    /// into one whole-tree invalidation per write. The owner is captured
    /// weakly; capturing it strongly formed a retain cycle through the
    /// cancellables stored on the owner itself.
    func forward(to owner: ObservableObjectPublisher,
                 from publishers: [ObservableObjectPublisher?]) {
        cancellables = publishers.compactMap { $0 }.map { publisher in
            publisher.sink { [weak self, weak owner] _ in
                Task { @MainActor in
                    guard let self, !self.forwardScheduled else { return }
                    self.forwardScheduled = true
                    Task { @MainActor in
                        self.forwardScheduled = false
                        owner?.send()
                    }
                }
            }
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

extension View {
    /// `scrollTargetBehavior(.viewAligned)` (iOS 17): no-op, no paging snap.
    /// FrontAMCore's version requires a behavior argument, so this
    /// no-argument form is unambiguous.
    func scrollTargetBehaviorCompat() -> some View { self }

    /// `listSectionSpacing(_:)` (iOS 17): no-op, default section spacing.
    func listSectionSpacingCompat(_ spacing: CGFloat) -> some View { self }

    /// `presentationSizing(.page)` (iOS 18): no-op, default sheet sizing.
    func presentationSizingCompat() -> some View { self }

    /// `containerRelativeFrame(_:alignment:_:)` (iOS 17) approximation using
    /// the key window width. Exact for full-width containers (the only use:
    /// home song columns); approximate in split view / popovers.
    /// Kept app-side (FrontAMCore's version measures the screen instead);
    /// the `(CGFloat, Axis.Set)` closure distinguishes it from FrontAMCore's
    /// `(CGFloat, Axis)` form.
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
