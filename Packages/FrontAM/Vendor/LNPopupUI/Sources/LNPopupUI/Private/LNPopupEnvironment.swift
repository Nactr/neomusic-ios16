//
//  LNPopupEnvironment.swift
//  LNPopupUI
//
//  Created by Léo Natan on 2020-08-06.
//  Copyright © 2020-2026 Léo Natan. All rights reserved.
//

import SwiftUI
import LNPopupController

prefix operator ^^
prefix operator ^?

#if swift(>=6.0)
@MainActor
#endif
internal final class LNPopupEnvironmentConsumer<T> {
	private let wrapped: T
	private unowned var consumer: AnyObject? = nil
	
	init?(_ wrapped: T?) {
		guard let wrapped = wrapped else {
			return nil
		}
		
		self.wrapped = wrapped
	}
	
	func consume(_ consumer: AnyObject) -> T? {
		guard self.consumer == nil || self.consumer === consumer else {
			return nil
		}
		
		self.consumer = consumer
		return wrapped
	}
}

internal
prefix func ^^<T>(_ wrapped: T?) -> LNPopupEnvironmentConsumer<T>? {
	LNPopupEnvironmentConsumer(wrapped)
}

#if swift(>=6.0)
@MainActor
#endif
internal final class LNPopupEnvironmentNullableConsumer<T> {
	private let wrapped: T?
	private unowned var consumer: AnyObject? = nil
	
	init?(_ wrapped: T?) {
		self.wrapped = wrapped
	}
	
	func consume(_ consumer: AnyObject) -> T?? {
		guard self.consumer == nil || self.consumer === consumer else {
			return nil
		}
		
		self.consumer = consumer
		return wrapped
	}
}

internal
prefix func ^?<T>(_ wrapped: T?) -> LNPopupEnvironmentNullableConsumer<T>? {
	LNPopupEnvironmentNullableConsumer(wrapped)
}

private struct PopupBarLayoutObserversKey: EnvironmentKey {
	static let defaultValue: [PopupBarLayoutObserver] = []
}

internal extension EnvironmentValues {
	private struct FrontAMEntry_popupInteractionStyleKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<UIViewController.PopupInteractionStyle>? = nil }
	var popupInteractionStyle: LNPopupEnvironmentConsumer<UIViewController.PopupInteractionStyle>? {
	    get { self[FrontAMEntry_popupInteractionStyleKey.self] }
	    set { self[FrontAMEntry_popupInteractionStyleKey.self] = newValue }
	}
	private struct FrontAMEntry_popupCloseButtonStyleKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<LNPopupCloseButton.Style>? = nil }
	var popupCloseButtonStyle: LNPopupEnvironmentConsumer<LNPopupCloseButton.Style>? {
	    get { self[FrontAMEntry_popupCloseButtonStyleKey.self] }
	    set { self[FrontAMEntry_popupCloseButtonStyleKey.self] = newValue }
	}
	private struct FrontAMEntry_popupCloseButtonPositioningKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<LNPopupCloseButton.Positioning>? = nil }
	var popupCloseButtonPositioning: LNPopupEnvironmentConsumer<LNPopupCloseButton.Positioning>? {
	    get { self[FrontAMEntry_popupCloseButtonPositioningKey.self] }
	    set { self[FrontAMEntry_popupCloseButtonPositioningKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarStyleKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<LNPopupBar.Style>? = nil }
	var popupBarStyle: LNPopupEnvironmentConsumer<LNPopupBar.Style>? {
	    get { self[FrontAMEntry_popupBarStyleKey.self] }
	    set { self[FrontAMEntry_popupBarStyleKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarProgressViewStyleKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<LNPopupBar.ProgressViewStyle>? = nil }
	var popupBarProgressViewStyle: LNPopupEnvironmentConsumer<LNPopupBar.ProgressViewStyle>? {
	    get { self[FrontAMEntry_popupBarProgressViewStyleKey.self] }
	    set { self[FrontAMEntry_popupBarProgressViewStyleKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarMarqueeScrollEnabledKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<Bool>? = nil }
	var popupBarMarqueeScrollEnabled: LNPopupEnvironmentConsumer<Bool>? {
	    get { self[FrontAMEntry_popupBarMarqueeScrollEnabledKey.self] }
	    set { self[FrontAMEntry_popupBarMarqueeScrollEnabledKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarShineEnabledKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<Bool>? = nil }
	var popupBarShineEnabled: LNPopupEnvironmentConsumer<Bool>? {
	    get { self[FrontAMEntry_popupBarShineEnabledKey.self] }
	    set { self[FrontAMEntry_popupBarShineEnabledKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarLimitFloatingContentWidthKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<Bool>? = nil }
	var popupBarLimitFloatingContentWidth: LNPopupEnvironmentConsumer<Bool>? {
	    get { self[FrontAMEntry_popupBarLimitFloatingContentWidthKey.self] }
	    set { self[FrontAMEntry_popupBarLimitFloatingContentWidthKey.self] = newValue }
	}
	private struct FrontAMEntry_popupHapticFeedbackEnabledKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<Bool>? = nil }
	var popupHapticFeedbackEnabled: LNPopupEnvironmentConsumer<Bool>? {
	    get { self[FrontAMEntry_popupHapticFeedbackEnabledKey.self] }
	    set { self[FrontAMEntry_popupHapticFeedbackEnabledKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarMarqueeRateKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<CGFloat>? = nil }
	var popupBarMarqueeRate: LNPopupEnvironmentConsumer<CGFloat>? {
	    get { self[FrontAMEntry_popupBarMarqueeRateKey.self] }
	    set { self[FrontAMEntry_popupBarMarqueeRateKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarMarqueeDelayKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<TimeInterval>? = nil }
	var popupBarMarqueeDelay: LNPopupEnvironmentConsumer<TimeInterval>? {
	    get { self[FrontAMEntry_popupBarMarqueeDelayKey.self] }
	    set { self[FrontAMEntry_popupBarMarqueeDelayKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarCoordinateMarqueeAnimationsKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<Bool>? = nil }
	var popupBarCoordinateMarqueeAnimations: LNPopupEnvironmentConsumer<Bool>? {
	    get { self[FrontAMEntry_popupBarCoordinateMarqueeAnimationsKey.self] }
	    set { self[FrontAMEntry_popupBarCoordinateMarqueeAnimationsKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarShouldExtendPopupBarUnderSafeAreaKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<Bool>? = nil }
	var popupBarShouldExtendPopupBarUnderSafeArea: LNPopupEnvironmentConsumer<Bool>? {
	    get { self[FrontAMEntry_popupBarShouldExtendPopupBarUnderSafeAreaKey.self] }
	    set { self[FrontAMEntry_popupBarShouldExtendPopupBarUnderSafeAreaKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarInheritsAppearanceFromDockingViewKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<Bool>? = nil }
	var popupBarInheritsAppearanceFromDockingView: LNPopupEnvironmentConsumer<Bool>? {
	    get { self[FrontAMEntry_popupBarInheritsAppearanceFromDockingViewKey.self] }
	    set { self[FrontAMEntry_popupBarInheritsAppearanceFromDockingViewKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarInheritsEnvironmentFontKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<Bool>? = nil }
	var popupBarInheritsEnvironmentFont: LNPopupEnvironmentConsumer<Bool>? {
	    get { self[FrontAMEntry_popupBarInheritsEnvironmentFontKey.self] }
	    set { self[FrontAMEntry_popupBarInheritsEnvironmentFontKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarBackgroundEffectKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentNullableConsumer<UIBlurEffect>? = nil }
	var popupBarBackgroundEffect: LNPopupEnvironmentNullableConsumer<UIBlurEffect>? {
	    get { self[FrontAMEntry_popupBarBackgroundEffectKey.self] }
	    set { self[FrontAMEntry_popupBarBackgroundEffectKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarFloatingBackgroundEffectKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentNullableConsumer<UIVisualEffect>? = nil }
	var popupBarFloatingBackgroundEffect: LNPopupEnvironmentNullableConsumer<UIVisualEffect>? {
	    get { self[FrontAMEntry_popupBarFloatingBackgroundEffectKey.self] }
	    set { self[FrontAMEntry_popupBarFloatingBackgroundEffectKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarFloatingBackgroundShadowKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentNullableConsumer<NSShadow>? = nil }
	var popupBarFloatingBackgroundShadow: LNPopupEnvironmentNullableConsumer<NSShadow>? {
	    get { self[FrontAMEntry_popupBarFloatingBackgroundShadowKey.self] }
	    set { self[FrontAMEntry_popupBarFloatingBackgroundShadowKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarFloatingBackgroundCornerConfigurationKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<Any?>? = nil }
	var popupBarFloatingBackgroundCornerConfiguration: LNPopupEnvironmentConsumer<Any?>? {
	    get { self[FrontAMEntry_popupBarFloatingBackgroundCornerConfigurationKey.self] }
	    set { self[FrontAMEntry_popupBarFloatingBackgroundCornerConfigurationKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarImageShadowKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentNullableConsumer<NSShadow>? = nil }
	var popupBarImageShadow: LNPopupEnvironmentNullableConsumer<NSShadow>? {
	    get { self[FrontAMEntry_popupBarImageShadowKey.self] }
	    set { self[FrontAMEntry_popupBarImageShadowKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarTitleTextAttributesKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<Any>? = nil }
	var popupBarTitleTextAttributes: LNPopupEnvironmentConsumer<Any>? {
	    get { self[FrontAMEntry_popupBarTitleTextAttributesKey.self] }
	    set { self[FrontAMEntry_popupBarTitleTextAttributesKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarSubtitleTextAttributesKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<Any>? = nil }
	var popupBarSubtitleTextAttributes: LNPopupEnvironmentConsumer<Any>? {
	    get { self[FrontAMEntry_popupBarSubtitleTextAttributesKey.self] }
	    set { self[FrontAMEntry_popupBarSubtitleTextAttributesKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarCustomBarViewKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<LNPopupBarCustomView>? = nil }
	var popupBarCustomBarView: LNPopupEnvironmentConsumer<LNPopupBarCustomView>? {
	    get { self[FrontAMEntry_popupBarCustomBarViewKey.self] }
	    set { self[FrontAMEntry_popupBarCustomBarViewKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarContextMenuKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<AnyView>? = nil }
	var popupBarContextMenu: LNPopupEnvironmentConsumer<AnyView>? {
	    get { self[FrontAMEntry_popupBarContextMenuKey.self] }
	    set { self[FrontAMEntry_popupBarContextMenuKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarCustomizerKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<((LNPopupBar) -> Void)>? = nil }
	var popupBarCustomizer: LNPopupEnvironmentConsumer<((LNPopupBar) -> Void)>? {
	    get { self[FrontAMEntry_popupBarCustomizerKey.self] }
	    set { self[FrontAMEntry_popupBarCustomizerKey.self] = newValue }
	}
	private struct FrontAMEntry_popupContentViewCustomizerKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<((LNPopupContentView) -> Void)>? = nil }
	var popupContentViewCustomizer: LNPopupEnvironmentConsumer<((LNPopupContentView) -> Void)>? {
	    get { self[FrontAMEntry_popupContentViewCustomizerKey.self] }
	    set { self[FrontAMEntry_popupContentViewCustomizerKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarCustomBarPrefersFullBarWidthKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<Bool>? = nil }
	var popupBarCustomBarPrefersFullBarWidth: LNPopupEnvironmentConsumer<Bool>? {
	    get { self[FrontAMEntry_popupBarCustomBarPrefersFullBarWidthKey.self] }
	    set { self[FrontAMEntry_popupBarCustomBarPrefersFullBarWidthKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarInheritsBottomBarMetricsKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<Bool>? = nil }
	var popupBarInheritsBottomBarMetrics: LNPopupEnvironmentConsumer<Bool>? {
	    get { self[FrontAMEntry_popupBarInheritsBottomBarMetricsKey.self] }
	    set { self[FrontAMEntry_popupBarInheritsBottomBarMetricsKey.self] = newValue }
	}
	private struct FrontAMEntry_popupContentAllowsContentTransitionKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<Bool>? = nil }
	var popupContentAllowsContentTransition: LNPopupEnvironmentConsumer<Bool>? {
	    get { self[FrontAMEntry_popupContentAllowsContentTransitionKey.self] }
	    set { self[FrontAMEntry_popupContentAllowsContentTransitionKey.self] = newValue }
	}
	private struct FrontAMEntry_popupOpensOverSplitViewKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<Bool>? = nil }
	var popupOpensOverSplitView: LNPopupEnvironmentConsumer<Bool>? {
	    get { self[FrontAMEntry_popupOpensOverSplitViewKey.self] }
	    set { self[FrontAMEntry_popupOpensOverSplitViewKey.self] = newValue }
	}
	private struct FrontAMEntry_popupBarAvoidsSplitViewPrimaryColumnKey: EnvironmentKey { static let defaultValue: LNPopupEnvironmentConsumer<Bool>? = nil }
	var popupBarAvoidsSplitViewPrimaryColumn: LNPopupEnvironmentConsumer<Bool>? {
	    get { self[FrontAMEntry_popupBarAvoidsSplitViewPrimaryColumnKey.self] }
	    set { self[FrontAMEntry_popupBarAvoidsSplitViewPrimaryColumnKey.self] = newValue }
	}
	
	var popupBarLayoutObservers: Array<PopupBarLayoutObserver> {
		get { self[PopupBarLayoutObserversKey.self] }
		set {
			var existing = self[PopupBarLayoutObserversKey.self]
			existing.append(contentsOf: newValue)
			self[PopupBarLayoutObserversKey.self] = existing
		}
	}
}

internal func UIImageOrientationToImageOrientation(_ o: UIImage.Orientation) -> Image.Orientation {
	switch o {
	case .up:
		return .up
	case .down:
		return .down
	case .left:
		return .left
	case .right:
		return .right
	case .upMirrored:
		return .upMirrored
	case .downMirrored:
		return .downMirrored
	case .leftMirrored:
		return .leftMirrored
	case .rightMirrored:
		return .rightMirrored
	@unknown default:
		return Image.Orientation(rawValue: UInt8(o.rawValue))!
	}
}
