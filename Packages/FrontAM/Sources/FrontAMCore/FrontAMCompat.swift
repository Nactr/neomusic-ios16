// iOS 16 compatibility shims for APIs introduced in iOS 17-26.
// Degradation is intentional: glass becomes material, zoom/symbol effects
// become no-ops, and scroll behaviors fall back to classic scrolling.
import Combine
import SwiftUI
import UIKit

// MARK: - ObservableObject helpers

public extension ObservableObject {
    /// Type-erased `objectWillChange` for existential protocol values.
    var frontAMObjectWillChange: AnyPublisher<Void, Never> {
        objectWillChange.map { _ in () }.eraseToAnyPublisher()
    }
}

/// Republishes another object's `objectWillChange` as a tick so that
/// DynamicProperty wrappers below can invalidate their owning view.
public final class FrontAMPublisherBox: ObservableObject, @unchecked Sendable {
    @Published public private(set) var tick = 0
    private var cancellable: AnyCancellable?
    private weak var targetObject: AnyObject?
    private var tickScheduled = false
    private let lock = NSLock()

    public init() {}

    /// `object` is the observed object (held weakly). DynamicProperty
    /// .update() runs before every body evaluation, so without this check
    /// every observing view tore down and recreated its Combine
    /// subscription on every update (per visible row, per publish). Pass
    /// nil only when the object is unknown; that keeps the old
    /// always-retarget behaviour.
    public func retarget(_ publisher: AnyPublisher<Void, Never>?,
                         object: AnyObject? = nil) {
        lock.lock()
        if let object, object === targetObject, cancellable != nil {
            lock.unlock()
            return
        }
        targetObject = object
        lock.unlock()
        let next = publisher?.sink { [weak self] in
            // Coalesce bursts: several @Published writes in one turn (and
            // nested objectWillChange forwarding) become one invalidation.
            guard let self else { return }
            self.lock.lock()
            let alreadyScheduled = self.tickScheduled
            self.tickScheduled = true
            self.lock.unlock()
            guard !alreadyScheduled else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.lock.lock(); self.tickScheduled = false; self.lock.unlock()
                self.tick &+= 1
            }
        }
        lock.lock(); cancellable = next; lock.unlock()
    }
}

/// Observes an optional ObservableObject held as a view property
/// (the iOS 16 replacement for @Observable tracking of optional models).
@propertyWrapper
public struct FrontAMObservedOptionalObject<Object: ObservableObject>: DynamicProperty {
    public var wrappedValue: Object?
    @StateObject private var box = FrontAMPublisherBox()

    public init(wrappedValue: Object?) {
        self.wrappedValue = wrappedValue
    }

    public mutating func update() {
        box.retarget(wrappedValue?.frontAMObjectWillChange, object: wrappedValue)
    }
}

/// Observes an ObservableObject stored in the environment under a key path,
/// where the value may be optional or an existential. Non-optional concrete
/// models use @EnvironmentObject instead.
@propertyWrapper
public struct FrontAMObservedEnvironment<Value>: DynamicProperty {
    @Environment private var value: Value
    private let publisher: (Value) -> AnyPublisher<Void, Never>?
    @StateObject private var box = FrontAMPublisherBox()

    public init(_ keyPath: KeyPath<EnvironmentValues, Value>,
                publisher: @escaping (Value) -> AnyPublisher<Void, Never>?) {
        _value = Environment(keyPath)
        self.publisher = publisher
    }

    public var wrappedValue: Value { value }

    public mutating func update() {
        box.retarget(publisher(value), object: Self.observedObject(of: value))
    }

    /// All call sites observe an optional class instance; recover its
    /// identity so retarget can skip redundant re-subscriptions. Returns
    /// nil for non-optional / value types (always-retarget fallback).
    private static func observedObject(of value: Value) -> AnyObject? {
        let mirror = Mirror(reflecting: value)
        guard mirror.displayStyle == .optional,
              let child = mirror.children.first else { return nil }
        return child.value as AnyObject
    }
}

// MARK: - ContentUnavailableView (iOS 17)

public struct ContentUnavailableView<Label: View, Description: View, Actions: View>: View {
    private let label: Label
    private let description: Description
    private let actions: Actions

    public init(@ViewBuilder label: () -> Label,
                @ViewBuilder description: () -> Description,
                @ViewBuilder actions: () -> Actions) {
        self.label = label()
        self.description = description()
        self.actions = actions()
    }

    fileprivate init(label: Label, description: Description, actions: Actions) {
        self.label = label
        self.description = description
        self.actions = actions
    }

    public var body: some View {
        VStack(spacing: 12) {
            label
                .font(.title3.weight(.semibold))
            description
                .font(.subheadline)
                .foregroundStyle(.secondary)
            actions
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 32)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
    }
}

public extension ContentUnavailableView where Description == EmptyView, Actions == EmptyView {
    init(@ViewBuilder label: () -> Label) {
        self.init(label: label(), description: EmptyView(), actions: EmptyView())
    }
}

public extension ContentUnavailableView where Actions == EmptyView {
    init(@ViewBuilder label: () -> Label, @ViewBuilder description: () -> Description) {
        self.init(label: label(), description: description(), actions: EmptyView())
    }
}

public extension ContentUnavailableView
where Label == SwiftUI.Label<Text, Image>, Description == EmptyView, Actions == EmptyView {
    init(_ title: String, systemImage: String) {
        self.init(label: SwiftUI.Label(title, systemImage: systemImage),
                  description: EmptyView(), actions: EmptyView())
    }
}

public extension ContentUnavailableView
where Label == SwiftUI.Label<Text, Image>, Description == Text, Actions == EmptyView {
    static func search(text: String) -> ContentUnavailableView<SwiftUI.Label<Text, Image>, Text, EmptyView> {
        ContentUnavailableView(label: SwiftUI.Label("没有找到结果", systemImage: "magnifyingglass"),
                               description: Text(text), actions: EmptyView())
    }
}

// MARK: - onChange with old/new values (iOS 17)

private struct FrontAMOnChangeModifier<Value: Equatable>: ViewModifier {
    let value: Value
    let initial: Bool
    let action: (Value, Value) -> Void
    @State private var previous: Value?
    @State private var didInitial = false

    func body(content: Content) -> some View {
        content
            .onChange(of: value) { newValue in
                action(previous ?? newValue, newValue)
                previous = newValue
            }
            .onAppear {
                if previous == nil { previous = value }
                if initial, !didInitial {
                    didInitial = true
                    action(value, value)
                }
            }
    }
}

public extension View {
    func onChangeCompat<Value: Equatable>(of value: Value, initial: Bool = false,
                                          action: @escaping (Value, Value) -> Void) -> some View {
        modifier(FrontAMOnChangeModifier(value: value, initial: initial, action: action))
    }

    func onChangeCompat<Value: Equatable>(of value: Value, initial: Bool = false,
                                          action: @escaping () -> Void) -> some View {
        modifier(FrontAMOnChangeModifier(value: value, initial: initial) { _, _ in action() })
    }
}

// MARK: - Geometry / scroll geometry (iOS 18)

private struct FrontAMGeometryPreferenceKey<Value: Equatable>: PreferenceKey {
    static var defaultValue: Value? { nil }
    static func reduce(value: inout Value?, nextValue: () -> Value?) {
        if let next = nextValue() { value = next }
    }
}

public struct FrontAMScrollGeometryCompat {
    public var contentOffset: CGPoint
    public var contentInsets: EdgeInsets
    public var containerSize: CGSize
    public var contentSize: CGSize
    public var visibleRect: CGRect

    public init(contentOffset: CGPoint = .zero, contentInsets: EdgeInsets = EdgeInsets(),
                containerSize: CGSize = .zero, contentSize: CGSize = .zero,
                visibleRect: CGRect = .zero) {
        self.contentOffset = contentOffset
        self.contentInsets = contentInsets
        self.containerSize = containerSize
        self.contentSize = contentSize
        self.visibleRect = visibleRect
    }
}

public extension View {
    func onGeometryChangeCompat<Value: Equatable>(for type: Value.Type,
                                                  of transform: @escaping (GeometryProxy) -> Value,
                                                  action: @escaping (Value) -> Void) -> some View {
        background {
            // Measurement only: the full-frame GeometryReader/Color.clear
            // must never intercept touches meant for views below the
            // measured view (e.g. the bottom-controls overlay sits above
            // the song title/artist/star/menu row on short screens).
            GeometryReader { proxy in
                Color.clear.preference(key: FrontAMGeometryPreferenceKey<Value>.self,
                                       value: transform(proxy))
            }
            .allowsHitTesting(false)
        }
        .onPreferenceChange(FrontAMGeometryPreferenceKey<Value>.self) { value in
            if let value { action(value) }
        }
    }

    /// No scroll-offset source exists pre-iOS 18 without introspecting the
    /// scroll view; the action fires once with zero geometry so dependent
    /// state starts from its resting value.
    func onScrollGeometryChangeCompat<Value: Equatable>(
        for type: Value.Type,
        of transform: @escaping (FrontAMScrollGeometryCompat) -> Value,
        action: @escaping (Value, Value) -> Void
    ) -> some View {
        onAppear {
            let value = transform(FrontAMScrollGeometryCompat())
            action(value, value)
        }
    }

    /// iOS 16 approximation of `onScrollVisibilityChange(threshold:)`.
    /// The old onAppear/onDisappear stand-in reported "visible" for as
    /// long as a lazy stack kept the view instantiated, so hero cards
    /// scrolled off horizontally (or above the fold in the vertical
    /// feed) kept their Metal/Canvas backdrops animating at 30fps while
    /// the user scrolled elsewhere. A background probe instead checks
    /// the view's actual intersection with the window a few times a
    /// second and only reports changes; the check itself is one rect
    /// conversion per animated card.
    func onScrollVisibilityChangeCompat(threshold: Double = 0.5,
                                        action: @escaping (Bool) -> Void) -> some View {
        background {
            FrontAMScrollVisibilityProbe(threshold: threshold, action: action)
        }
    }
}

private struct FrontAMScrollVisibilityProbe: UIViewRepresentable {
    let threshold: Double
    let action: (Bool) -> Void

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.threshold = threshold
        view.action = action
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) {
        view.threshold = threshold
        view.action = action
        view.checkVisibility()
    }

    static func dismantleUIView(_ view: ProbeView, coordinator: ()) {
        view.stop()
    }

    @MainActor
    final class ProbeView: UIView {
        var threshold: Double = 0.5
        var action: ((Bool) -> Void)?
        private var timer: Timer?
        private var lastReported: Bool?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            backgroundColor = .clear
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil {
                stop()
                report(false)
            } else {
                startTimerIfNeeded()
                // Bounds may still be zero here; layoutSubviews and the
                // timer report the settled value.
                checkVisibility()
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            checkVisibility()
        }

        func stop() {
            timer?.invalidate()
            timer = nil
        }

        private func startTimerIfNeeded() {
            guard timer == nil else { return }
            // .common so checks keep running during scroll tracking;
            // 5Hz bounds the pause latency after scrolling offscreen
            // without measurable main-thread cost.
            let timer = Timer(timeInterval: 0.2, target: self,
                              selector: #selector(timerFired), userInfo: nil, repeats: true)
            timer.tolerance = 0.05
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }

        @objc private func timerFired() {
            checkVisibility()
        }

        func checkVisibility() {
            guard let window, bounds.width > 0, bounds.height > 0 else { return }
            let frameInWindow = convert(bounds, to: window)
            let visible = frameInWindow.intersection(window.bounds)
            let fraction = visible.isNull || visible.isEmpty
                ? 0
                : Double(visible.width * visible.height) / Double(bounds.width * bounds.height)
            report(fraction >= max(threshold, 0.001))
        }

        private func report(_ visible: Bool) {
            guard lastReported != visible else { return }
            lastReported = visible
            // Checks run from layoutSubviews/updateUIView; mutating the
            // caller's @State synchronously there is a view-update
            // violation, so deliver on the next runloop turn.
            let action = action
            DispatchQueue.main.async { action?(visible) }
        }
    }
}

// MARK: - Layout / scroll modifiers (iOS 17-26), degraded

public enum FrontAMScrollMarginsPlacement {
    case scrollContent
    case scrollIndicators
    case automatic
}

public enum FrontAMToolbarMinimizationBehaviorCompat {
    case automatic, never, onScrollDown, onScrollUp
}

public enum FrontAMToolbarMinimizationRestorationCompat {
    case automatic, atScrollEdge, never
}

public enum FrontAMToolbarMinimizationSafeAreaAdjustmentCompat {
    case automatic, disabled, enabled
}

public enum FrontAMToolbarPlacementCompat {
    case navigationBar, tabBar, bottomBar, topBarLeading, topBarTrailing, principal, automatic
}

public enum FrontAMToolbarTitleDisplayModeCompat {
    case automatic, inline, inlineLarge, large
}

public enum FrontAMScrollBounceBehaviorCompat {
    case automatic, always, basedOnSize
}

public enum FrontAMMenuActionDismissBehaviorCompat {
    case automatic, enabled, disabled
}

public struct FrontAMSearchDictationBehaviorCompat {
    public enum Activation {
        case onLook, onDictation, automatic
    }

    public static func inline(activation: Activation) -> FrontAMSearchDictationBehaviorCompat {
        FrontAMSearchDictationBehaviorCompat()
    }

    public static var automatic: FrontAMSearchDictationBehaviorCompat {
        FrontAMSearchDictationBehaviorCompat()
    }
}

public struct FrontAMSymbolEffectCompat {
    public static var replace: FrontAMSymbolEffectCompat { FrontAMSymbolEffectCompat() }
    public var downUp: FrontAMSymbolEffectCompat { self }
    public var upUp: FrontAMSymbolEffectCompat { self }
    public var wholeSymbol: FrontAMSymbolEffectCompat { self }
    public var byLayer: FrontAMSymbolEffectCompat { self }
}

public enum FrontAMContentTransitionCompat {
    case identity
    case opacity
    case interpolate
    case numericText(countsDown: Bool = false)
    case symbolEffect(FrontAMSymbolEffectCompat)
}

public struct FrontAMNavigationTransitionCompat {
    public static func zoom<ID: Hashable>(sourceID: ID, in namespace: Namespace.ID) -> FrontAMNavigationTransitionCompat {
        FrontAMNavigationTransitionCompat()
    }

    public static var automatic: FrontAMNavigationTransitionCompat {
        FrontAMNavigationTransitionCompat()
    }
}

public enum FrontAMGlassEffectCompat {
    case regular
    case clear
    case identity
}

public extension View {
    /// contentMargins (iOS 17) approximated with padding. NOTE: on a
    /// horizontal ScrollView this insets the scroll frame itself, clipping
    /// cards short of the screen edges; horizontal shelves must instead
    /// pad their LazyHStack content (see HomeFeedView shelves).
    func contentMarginsCompat(_ edges: Edge.Set, _ length: CGFloat?,
                              for placement: FrontAMScrollMarginsPlacement = .automatic) -> some View {
        padding(edges, length)
    }

    /// safeAreaPadding (iOS 17) approximated with padding.
    func safeAreaPaddingCompat(_ edges: Edge.Set = .all, _ length: CGFloat? = nil) -> some View {
        padding(edges, length)
    }

    func scrollTargetBehaviorCompat(_ behavior: FrontAMScrollTargetBehaviorCompat) -> some View { self }
    func scrollTargetLayoutCompat(isEnabled: Bool = true) -> some View { self }
    func scrollClipDisabledCompat(_ disabled: Bool = true) -> some View { self }
    func scrollBounceBehaviorCompat(_ behavior: FrontAMScrollBounceBehaviorCompat,
                                    axes: Axis.Set = [.vertical]) -> some View { self }
    func defaultScrollAnchorCompat(_ anchor: UnitPoint?,
                                   for role: FrontAMScrollAnchorRoleCompat = .automatic) -> some View { self }
    func scrollPositionCompat<ID: Hashable>(id: Binding<ID?>, anchor: UnitPoint? = nil) -> some View { self }
    func geometryGroupCompat() -> some View { self }
    func selectionDisabledCompat(_ disabled: Bool = true) -> some View { self }
    func searchDictationBehaviorCompat(_ behavior: FrontAMSearchDictationBehaviorCompat) -> some View { self }
    func menuActionDismissBehaviorCompat(_ behavior: FrontAMMenuActionDismissBehaviorCompat) -> some View { self }
    func scrollEdgeEffectHiddenCompat(_ hidden: Bool = true, for edges: Edge.Set = .all) -> some View { self }
    func toolbarTitleDisplayModeCompat(_ mode: FrontAMToolbarTitleDisplayModeCompat) -> some View { self }

    func toolbarMinimizationBehaviorCompat(_ behavior: FrontAMToolbarMinimizationBehaviorCompat,
                                           for placement: FrontAMToolbarPlacementCompat) -> some View { self }
    func toolbarMinimizationRestorationCompat(_ restoration: FrontAMToolbarMinimizationRestorationCompat,
                                              for placement: FrontAMToolbarPlacementCompat) -> some View { self }
    func toolbarMinimizationSafeAreaAdjustmentCompat(_ adjustment: FrontAMToolbarMinimizationSafeAreaAdjustmentCompat,
                                                     for placement: FrontAMToolbarPlacementCompat) -> some View { self }

    func presentationBackgroundCompat<Background: View>(_ background: Background) -> some View {
        self.background(background)
    }

    func contentTransitionCompat(_ transition: FrontAMContentTransitionCompat) -> some View { self }

    func matchedTransitionSourceCompat<ID: Hashable>(id: ID, in namespace: Namespace.ID,
                                                     isEnabled: Bool = true) -> some View { self }
    func navigationTransitionCompat(_ transition: FrontAMNavigationTransitionCompat) -> some View { self }

    /// glassEffect (iOS 26) degraded to ultra-thin material in the same shape.
    func glassEffectCompat<Shape: SwiftUI.Shape>(_ glass: FrontAMGlassEffectCompat = .regular,
                                                 in shape: Shape) -> some View {
        background(.ultraThinMaterial, in: shape)
    }

    /// containerRelativeFrame (iOS 17) approximated against the screen size;
    /// the shelves using it span the full width on iPhone.
    @ViewBuilder
    func containerRelativeFrameCompat(_ axes: Axis.Set,
                                      alignment: Alignment = .center,
                                      _ length: @escaping (CGFloat, Axis) -> CGFloat) -> some View {
        if axes.contains(.horizontal), axes.contains(.vertical) {
            frame(width: length(UIScreen.main.bounds.width, .horizontal),
                  height: length(UIScreen.main.bounds.height, .vertical),
                  alignment: alignment)
        } else if axes.contains(.horizontal) {
            frame(width: length(UIScreen.main.bounds.width, .horizontal), alignment: alignment)
        } else {
            frame(height: length(UIScreen.main.bounds.height, .vertical), alignment: alignment)
        }
    }
}

public enum FrontAMScrollTargetBehaviorCompat {
    case automatic
    case paging
    case viewAligned
}

public enum FrontAMScrollTargetLimitBehaviorCompat {
    case always, never, automatic
}

public enum FrontAMScrollAnchorRoleCompat {
    case automatic, alignment, initialOffset, sizeChanges
}

// MARK: - Gesture recognizer host (UIGestureRecognizerRepresentable, iOS 18)

/// Installs a UIKit gesture recognizer on the background view's superview,
/// approximating SwiftUI's iOS 18 `View.gesture(_:)` representable support.
public struct FrontAMGestureRecognizerHost<Recognizer: UIGestureRecognizer>: UIViewRepresentable {
    private let makeRecognizer: @MainActor () -> Recognizer
    private let updateRecognizer: @MainActor (Recognizer) -> Void

    public init(make: @escaping @MainActor () -> Recognizer,
                update: @escaping @MainActor (Recognizer) -> Void = { _ in }) {
        makeRecognizer = make
        updateRecognizer = update
    }

    @MainActor
    public final class Coordinator {
        var recognizer: Recognizer?
    }

    public func makeCoordinator() -> Coordinator { Coordinator() }

    public func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    public func updateUIView(_ view: UIView, context: Context) {
        let coordinator = context.coordinator
        if coordinator.recognizer == nil {
            coordinator.recognizer = makeRecognizer()
        }
        guard let recognizer = coordinator.recognizer else { return }
        updateRecognizer(recognizer)
        // Hosted recognizers observe/drag on an ancestor view; they must
        // never delay touch delivery to buttons underneath, or taps on
        // menu/star buttons in the player appear dead.
        recognizer.delaysTouchesBegan = false
        recognizer.delaysTouchesEnded = false
        DispatchQueue.main.async { [weak view] in
            guard let host = view?.superview, recognizer.view !== host else { return }
            recognizer.view?.removeGestureRecognizer(recognizer)
            host.addGestureRecognizer(recognizer)
        }
    }

    public static func dismantleUIView(_ view: UIView, coordinator: Coordinator) {
        if let recognizer = coordinator.recognizer {
            recognizer.view?.removeGestureRecognizer(recognizer)
        }
        coordinator.recognizer = nil
    }
}

public extension View {
    func frontAMGestureRecognizer<Recognizer: UIGestureRecognizer>(
        make: @escaping @MainActor () -> Recognizer,
        update: @escaping @MainActor (Recognizer) -> Void = { _ in }
    ) -> some View {
        background { FrontAMGestureRecognizerHost(make: make, update: update) }
    }
}

// MARK: - Accessibility announcements (iOS 17)

public func frontAMPostAccessibilityAnnouncement(_ message: String) {
    UIAccessibility.post(notification: .announcement, argument: message)
}

public func frontAMPostAccessibilityAnnouncement(_ message: AttributedString) {
    UIAccessibility.post(notification: .announcement, argument: String(message.characters))
}

// MARK: - Mutex (Synchronization, iOS 18)

public final class FrontAMMutex<Value>: @unchecked Sendable {
    private var value: Value
    private let lock = NSLock()

    public init(_ value: Value) { self.value = value }

    public func withLock<Result>(_ body: (inout Value) throws -> Result) rethrows -> Result {
        lock.lock()
        defer { lock.unlock() }
        return try body(&value)
    }
}

// MARK: - Animation completion / transactions (iOS 17)

public enum FrontAMAnimationCompletionCriteria {
    case logicallyComplete
    case removed
}

/// iOS 16 approximation of `withAnimation(_:completionCriteria:_:completion:)`.
/// The completion fires after a fixed delay because `Animation` duration
/// cannot be introspected on iOS 16.
public func withAnimation<Result>(_ animation: Animation? = .default,
                                  completionCriteria: FrontAMAnimationCompletionCriteria,
                                  _ body: () throws -> Result,
                                  completion: @escaping () -> Void) rethrows -> Result {
    var outcome: Swift.Result<Result, Error>!
    withAnimation(animation) { outcome = Swift.Result { try body() } }
    let result = try! outcome.get() // body is non-throwing at all call sites; rethrows cannot rethrow a captured error
    if animation == nil {
        DispatchQueue.main.async(execute: completion)
    } else {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: completion)
    }
    return result
}

/// Box for crossing isolation boundaries in the shims below; callers are
/// main-actor UI code in practice.
public final class FrontAMUncheckedBox<T>: @unchecked Sendable {
    public var value: T
    public init(_ value: T) { self.value = value }
}

/// iOS 16 approximation of SwiftUI's `withTransaction(_:_:)`: honors
/// `disablesAnimations`, otherwise runs the body as-is.
///
/// `body` is non-escaping, matching the system signature, so callers in
/// classes may reference `self` implicitly. `performWithoutAnimation`
/// takes an escaping closure, so the body is boxed via
/// `withoutActuallyEscaping`; it still runs synchronously before this
/// function returns and never actually escapes.
public func withTransactionCompat<Result>(_ transaction: Transaction,
                                    _ body: () throws -> Result) rethrows -> Result {
    if transaction.disablesAnimations {
        let outcomeBox = FrontAMUncheckedBox<Swift.Result<Result, Error>?>(nil)
        withoutActuallyEscaping(body) { escapable in
            let bodyBox = FrontAMUncheckedBox(escapable)
            UIView.performWithoutAnimation { outcomeBox.value = Swift.Result { try bodyBox.value() } }
        }
        return try! outcomeBox.value!.get() // body is non-throwing at all call sites; rethrows cannot rethrow a captured error
    }
    return try body()
}
