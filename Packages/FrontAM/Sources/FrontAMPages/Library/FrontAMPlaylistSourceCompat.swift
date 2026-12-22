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
        box.retarget(wrappedValue.frontAMObjectWillChange)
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
        box.retarget(wrappedValue?.frontAMObjectWillChange)
    }
}
