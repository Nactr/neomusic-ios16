import FrontAMCore
import SwiftUI
import UIKit

public struct FrontAMTabItem<Tab: Hashable> {
    public let id: Tab
    public let identifier: String
    public let title: String
    public let image: UIImage?
    public let isSearch: Bool
    let makeController: @MainActor () -> UIViewController
    let updateNavigationAppearance: ((UIUserInterfaceStyle) -> Void)?

    public init(id: Tab, identifier: String, title: String, image: UIImage? = nil, isSearch: Bool = false,
                makeController: @escaping @MainActor () -> UIViewController,
                updateNavigationAppearance: ((UIUserInterfaceStyle) -> Void)? = nil) {
        self.id = id
        self.identifier = identifier
        self.title = title
        self.image = image
        self.isSearch = isSearch
        self.makeController = makeController
        self.updateNavigationAppearance = updateNavigationAppearance
    }
}

public struct FrontAMTabGroup<Tab: Hashable> {
    public let identifier: String
    public let title: String
    public let image: UIImage?
    public let replacesTopTab: Tab?
    public let children: [Tab]
    public let sidebarOnly: Bool
    public let allowsReordering: Bool

    public init(identifier: String, title: String, image: UIImage? = nil,
                replacesTopTab: Tab? = nil, children: [Tab],
                sidebarOnly: Bool = true, allowsReordering: Bool = true) {
        self.identifier = identifier
        self.title = title
        self.image = image
        self.replacesTopTab = replacesTopTab
        self.children = children
        self.sidebarOnly = sidebarOnly
        self.allowsReordering = allowsReordering
    }
}

extension EnvironmentValues {
    private struct FrontAMEntry_frontAMSidebarVisibleKey: EnvironmentKey {
        static let defaultValue: Bool = false
    }

    public var frontAMSidebarVisible: Bool {
        get { self[FrontAMEntry_frontAMSidebarVisibleKey.self] }
        set { self[FrontAMEntry_frontAMSidebarVisibleKey.self] = newValue }
    }
}

/// Classic UITabBarController shell. The iOS 18+ tab/sidebar API
/// (UITab, tab groups, sidebar, tab-bar minimization) is degraded:
/// sidebar groups collapse to their `replacesTopTab` entry and the
/// sidebar is never shown, so `frontAMSidebarVisible` stays false.
public struct FrontAMTabs<Tab: Hashable>: UIViewControllerRepresentable {
    @Binding private var selection: Tab
    private let colorScheme: ColorScheme?
    private let orderStore: FrontAMTabStorage?
    private let customizationIdentifier: String?
    private let order: () -> [Tab]
    private let sidebarGroups: () -> [FrontAMTabGroup<Tab>]
    private let retainsHiddenTab: (Tab) -> Bool
    private let sidebarBottomView: ((EnvironmentValues) -> AnyView)?
    private let onSidebarVisibilityChange: ((Bool) -> Void)?
    private let items: (EnvironmentValues) -> [FrontAMTabItem<Tab>]

    public init(selection: Binding<Tab>, colorScheme: ColorScheme? = nil, orderStore: FrontAMTabStorage? = nil,
                customizationIdentifier: String? = nil,
                order: @escaping () -> [Tab],
                sidebarGroups: @escaping () -> [FrontAMTabGroup<Tab>] = { [] },
                retainsHiddenTab: @escaping (Tab) -> Bool = { _ in false },
                sidebarBottomView: ((EnvironmentValues) -> AnyView)? = nil,
                onSidebarVisibilityChange: ((Bool) -> Void)? = nil,
                items: @escaping (EnvironmentValues) -> [FrontAMTabItem<Tab>]) {
        _selection = selection
        self.colorScheme = colorScheme
        self.orderStore = orderStore
        self.customizationIdentifier = customizationIdentifier
        self.order = order
        self.sidebarGroups = sidebarGroups
        self.retainsHiddenTab = retainsHiddenTab
        self.sidebarBottomView = sidebarBottomView
        self.onSidebarVisibilityChange = onSidebarVisibilityChange
        self.items = items
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(selection: $selection, order: order, sidebarGroups: sidebarGroups,
                    onSidebarVisibilityChange: onSidebarVisibilityChange)
    }

    public func makeUIViewController(context: Context) -> UITabBarController {
        let coordinator = context.coordinator
        coordinator.updateItems(items(context.environment), retaining: retainsHiddenTab)
        let controller = UITabBarController()
        controller.delegate = coordinator
        if #available(iOS 26.0, *) {
            controller.tabBarMinimizeBehavior = UIDevice.current.userInterfaceIdiom == .pad ? .never : .onScrollDown
        }
        coordinator.controller = controller
        coordinator.observeOrder(in: orderStore?.defaults)
        UIView.performWithoutAnimation {
            coordinator.performControllerUpdate {
                let order = order()
                coordinator.apply(order, groups: sidebarGroups(), to: controller, animated: false, force: true)
                coordinator.select(selection, in: controller, fallbackOrder: order)
                coordinator.lastSyncedSelection = coordinator.effectiveID(for: selection, in: order)
                coordinator.pendingNativeSelection = nil
                coordinator.staleSelectionsBeforePending.removeAll()
            }
        }
        updateAppearance(of: controller, coordinator: coordinator)
        coordinator.reportSidebarVisibility()
        return controller
    }

    public func updateUIViewController(_ controller: UITabBarController, context: Context) {
        let coordinator = context.coordinator
        coordinator.selection = $selection
        coordinator.order = order
        coordinator.sidebarGroups = sidebarGroups
        coordinator.onSidebarVisibilityChange = onSidebarVisibilityChange
        coordinator.updateItems(items(context.environment), retaining: retainsHiddenTab)
        coordinator.observeOrder(in: orderStore?.defaults)
        let desired = order()
        coordinator.apply(desired, groups: sidebarGroups(), to: controller,
                          animated: !coordinator.appliedOrder.isEmpty)
        coordinator.syncSelection(selection, desired: desired, in: controller)
        updateAppearance(of: controller, coordinator: coordinator)
        coordinator.reportSidebarVisibility()
    }

    private func updateAppearance(of controller: UITabBarController, coordinator: Coordinator) {
        coordinator.updateNavigationAppearance(systemStyle: controller.traitCollection.userInterfaceStyle)
        let style = colorScheme.map { UIUserInterfaceStyle($0) } ?? controller.traitCollection.userInterfaceStyle
        Self.applySelectedItemAppearance(style, to: controller.tabBar)
        controller.overrideUserInterfaceStyle = colorScheme.map { UIUserInterfaceStyle($0) } ?? .unspecified
        for child in controller.children {
            if let nav = child as? UINavigationController {
                nav.overrideUserInterfaceStyle = style
            }
        }
    }

    private static func applySelectedItemAppearance(_ style: UIUserInterfaceStyle, to bar: UITabBar) {
        if bar.overrideUserInterfaceStyle != style { bar.overrideUserInterfaceStyle = style }
        guard let item = bar.selectedItem else { return }
        let standard = item.standardAppearance ?? bar.standardAppearance
        if item.standardAppearance?.overrideUserInterfaceStyle != style {
            let appearance = standard.copy()
            appearance.overrideUserInterfaceStyle = style
            item.standardAppearance = appearance
        }
        if item.scrollEdgeAppearance?.overrideUserInterfaceStyle != style {
            let appearance = (item.scrollEdgeAppearance ?? bar.scrollEdgeAppearance ?? standard).copy()
            appearance.overrideUserInterfaceStyle = style
            item.scrollEdgeAppearance = appearance
        }
    }

    @MainActor public final class Coordinator: NSObject, UITabBarControllerDelegate {
        struct GroupSignature: Equatable {
            let identifier: String
            let title: String
            let replacesTopTab: Tab?
            let children: [Tab]
            let sidebarOnly: Bool
        }

        fileprivate var selection: Binding<Tab>
        fileprivate var order: () -> [Tab]
        fileprivate var sidebarGroups: () -> [FrontAMTabGroup<Tab>]
        fileprivate var onSidebarVisibilityChange: ((Bool) -> Void)?
        private(set) var builtControllers: [Tab: UIViewController] = [:]
        private var lastReportedSidebarVisible: Bool?
        fileprivate var appliedOrder: [Tab] = []
        fileprivate var appliedGroups: [GroupSignature] = []
        fileprivate weak var controller: UITabBarController?
        fileprivate var lastSyncedSelection: Tab?
        fileprivate var pendingNativeSelection: Tab?
        fileprivate var staleSelectionsBeforePending: Set<Tab> = []
        private var isUpdatingController = false
        private var items: [Tab: FrontAMTabItem<Tab>] = [:]
        private var observedDefaults: UserDefaults?

        fileprivate init(selection: Binding<Tab>, order: @escaping () -> [Tab],
                         sidebarGroups: @escaping () -> [FrontAMTabGroup<Tab>],
                         onSidebarVisibilityChange: ((Bool) -> Void)?) {
            self.selection = selection
            self.order = order
            self.sidebarGroups = sidebarGroups
            self.onSidebarVisibilityChange = onSidebarVisibilityChange
        }

        fileprivate func reportSidebarVisibility() {
            // No sidebar in the classic shell.
            let visible = false
            guard lastReportedSidebarVisible != visible else { return }
            lastReportedSidebarVisible = visible
            onSidebarVisibilityChange?(visible)
        }

        fileprivate static func groupSignature(_ groups: [FrontAMTabGroup<Tab>]) -> [GroupSignature] {
            groups.map {
                GroupSignature(identifier: $0.identifier, title: $0.title,
                               replacesTopTab: $0.replacesTopTab, children: $0.children,
                               sidebarOnly: $0.sidebarOnly)
            }
        }

        fileprivate func performControllerUpdate(_ body: () -> Void) {
            let wasUpdating = isUpdatingController
            isUpdatingController = true
            defer { isUpdatingController = wasUpdating }
            body()
        }

        /// Maps a sidebar-group child selection onto the visible top tab.
        fileprivate func effectiveID(for id: Tab, in order: [Tab]) -> Tab {
            if order.contains(id) { return id }
            for spec in sidebarGroups() where spec.children.contains(id) {
                if let primary = spec.replacesTopTab, order.contains(primary) {
                    return primary
                }
            }
            return id
        }

        fileprivate func fallback(in order: [Tab]) -> Tab? {
            order.first { builtControllers[$0] != nil && items[$0]?.isSearch != true } ?? order.first
        }

        fileprivate func select(_ id: Tab, in controller: UITabBarController, fallbackOrder: [Tab]) {
            let effective = effectiveID(for: id, in: fallbackOrder)
            if let index = appliedOrder.firstIndex(of: effective) {
                if controller.selectedIndex != index { controller.selectedIndex = index }
            } else if let fallback = fallback(in: fallbackOrder),
                      let index = appliedOrder.firstIndex(of: fallback) {
                if controller.selectedIndex != index { controller.selectedIndex = index }
            }
        }

        func syncSelection(_ selection: Tab, desired: [Tab], in controller: UITabBarController) {
            let resolved = effectiveID(for: selection, in: desired)
            if let pending = pendingNativeSelection {
                if resolved == pending {
                    pendingNativeSelection = nil
                    staleSelectionsBeforePending.removeAll()
                    lastSyncedSelection = resolved
                } else if resolved == lastSyncedSelection || staleSelectionsBeforePending.contains(resolved) {
                    if appliedOrder.contains(resolved) { return }
                    pendingNativeSelection = nil
                    staleSelectionsBeforePending.removeAll()
                } else {
                    pendingNativeSelection = nil
                    staleSelectionsBeforePending.removeAll()
                }
            } else if resolved == lastSyncedSelection, appliedOrder.contains(resolved) {
                return
            }

            performControllerUpdate {
                if appliedOrder.contains(resolved) {
                    select(resolved, in: controller, fallbackOrder: desired)
                    lastSyncedSelection = resolved
                } else if let fallback = fallback(in: desired) {
                    select(fallback, in: controller, fallbackOrder: desired)
                    pendingNativeSelection = nil
                    staleSelectionsBeforePending.removeAll()
                    lastSyncedSelection = fallback
                    if self.selection.wrappedValue != fallback { self.selection.wrappedValue = fallback }
                }
            }
        }

        func updateItems(_ items: [FrontAMTabItem<Tab>], retaining: (Tab) -> Bool) {
            self.items = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
            builtControllers = builtControllers.filter { self.items[$0.key] != nil || retaining($0.key) }
            for (id, controller) in builtControllers {
                if let item = self.items[id] {
                    configureTabBarItem(of: controller, with: item)
                }
            }
        }

        private func configureTabBarItem(of controller: UIViewController, with item: FrontAMTabItem<Tab>) {
            let resolvedImage = item.isSearch ? (item.image ?? UIImage(systemName: "magnifyingglass")) : item.image
            if controller.tabBarItem.title != item.title {
                controller.tabBarItem.title = item.title
            }
            if controller.tabBarItem.image !== resolvedImage {
                controller.tabBarItem.image = resolvedImage
            }
        }

        private func ensureController(for id: Tab) -> UIViewController? {
            guard let item = items[id] else { return nil }
            if let existing = builtControllers[id] {
                configureTabBarItem(of: existing, with: item)
                return existing
            }
            let controller = item.makeController()
            configureTabBarItem(of: controller, with: item)
            builtControllers[id] = controller
            return controller
        }

        fileprivate func updateNavigationAppearance(systemStyle: UIUserInterfaceStyle) {
            let extra = appliedGroups.flatMap(\.children)
            for id in appliedOrder + extra { items[id]?.updateNavigationAppearance?(systemStyle) }
        }

        fileprivate func observeOrder(in defaults: UserDefaults?) {
            guard observedDefaults !== defaults else { return }
            if let observedDefaults {
                NotificationCenter.default.removeObserver(self, name: UserDefaults.didChangeNotification, object: observedDefaults)
            }
            observedDefaults = defaults
            if let defaults {
                NotificationCenter.default.addObserver(self, selector: #selector(storedOrderChanged),
                                                       name: UserDefaults.didChangeNotification, object: defaults)
            }
        }

        @objc private func storedOrderChanged() {
            DispatchQueue.main.async { [weak self] in
                guard let self, let controller else { return }
                apply(order(), groups: sidebarGroups(), to: controller, animated: true)
            }
        }

        func apply(_ order: [Tab], groups: [FrontAMTabGroup<Tab>] = [], to controller: UITabBarController,
                   animated: Bool, force: Bool = false) {
            let nextGroups = Self.groupSignature(groups)
            guard force || appliedOrder != order || appliedGroups != nextGroups else { return }
            let controllers = order.compactMap { ensureController(for: $0) }
            guard controllers.count == order.count else { return }
            let selectedID = appliedOrder.indices.contains(controller.selectedIndex)
                ? appliedOrder[controller.selectedIndex] : nil
            performControllerUpdate {
                controller.setViewControllers(controllers, animated: animated)
                appliedOrder = order
                appliedGroups = nextGroups
                if let selectedID, order.contains(selectedID) {
                    select(selectedID, in: controller, fallbackOrder: order)
                    lastSyncedSelection = selectedID
                } else if let fallback = fallback(in: order) {
                    select(fallback, in: controller, fallbackOrder: order)
                    pendingNativeSelection = nil
                    staleSelectionsBeforePending.removeAll()
                    lastSyncedSelection = fallback
                    if selection.wrappedValue != fallback { selection.wrappedValue = fallback }
                }
            }
        }

        deinit { NotificationCenter.default.removeObserver(self) }

        // MARK: - UITabBarControllerDelegate

        public func tabBarController(_ tabBarController: UITabBarController,
                                     shouldSelect viewController: UIViewController) -> Bool {
            guard !isUpdatingController else { return true }
            // Reselecting the current tab pops its navigation stack to root.
            if tabBarController.selectedViewController === viewController,
               let nav = viewController as? UINavigationController,
               nav.viewControllers.count > 1 {
                nav.popToRootViewController(animated: true)
            }
            return true
        }

        public func tabBarController(_ tabBarController: UITabBarController,
                                     didSelect viewController: UIViewController) {
            guard !isUpdatingController else { return }
            guard appliedOrder.indices.contains(tabBarController.selectedIndex) else { return }
            let id = appliedOrder[tabBarController.selectedIndex]
            if selection.wrappedValue != id {
                if let previous = pendingNativeSelection ?? lastSyncedSelection, previous != id {
                    staleSelectionsBeforePending.insert(previous)
                }
                pendingNativeSelection = id
                selection.wrappedValue = id
            } else if let previous = pendingNativeSelection, previous != id {
                pendingNativeSelection = nil
                staleSelectionsBeforePending.removeAll()
                lastSyncedSelection = id
            }
        }
    }
}
