// iOS 16 observation wrappers for the existential playlist source,
// replacing @Observable tracking of `any FrontAMPlaylistSource` view properties.
import FrontAMCore
import SwiftUI

@propertyWrapper
public struct FrontAMObservedPlaylistSource: DynamicProperty {
    public var wrappedValue: any FrontAMPlaylistSource
    @StateObject private var box = FrontAMPublisherBox()

    public init(wrappedValue: any FrontAMPlaylistSource) {
        self.wrappedValue = wrappedValue
    }

    public mutating func update() {
        let packed = FrontAMUncheckedBox((box, wrappedValue))
        MainActor.assumeIsolated { packed.value.0.retarget(packed.value.1.frontAMObjectWillChange, object: packed.value.1) }
    }
}

@propertyWrapper
public struct FrontAMObservedPlaylistSourceOptional: DynamicProperty {
    public var wrappedValue: (any FrontAMPlaylistSource)?
    @StateObject private var box = FrontAMPublisherBox()

    public init(wrappedValue: (any FrontAMPlaylistSource)?) {
        self.wrappedValue = wrappedValue
    }

    public mutating func update() {
        let packed = FrontAMUncheckedBox((box, wrappedValue))
        MainActor.assumeIsolated { packed.value.0.retarget(packed.value.1?.frontAMObjectWillChange, object: packed.value.1) }
    }
}
