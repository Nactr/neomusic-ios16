import Combine
import SwiftUI

public protocol FrontAMSpectrumSource: AnyObject {
    func subscribeSpectrum() -> AnyObject
}

@MainActor public protocol FrontAMTrackPlayback: AnyObject, ObservableObject {
    var frontAMObjectWillChange: AnyPublisher<Void, Never> { get }
    var currentSongID: String? { get }
    var isPlaying: Bool { get }
    var isLoading: Bool { get }
    var playbackSourceTitle: String? { get }
    var playbackSpectrum: (any FrontAMSpectrumSource)? { get }
    func spectrumLevels() -> [Float]
}

extension EnvironmentValues {
    private struct FrontAMEntry_songRowPlaybackKey: EnvironmentKey { static var defaultValue: (any FrontAMTrackPlayback)? { nil } }
    public var songRowPlayback: (any FrontAMTrackPlayback)? {
        get { self[FrontAMEntry_songRowPlaybackKey.self] }
        set { self[FrontAMEntry_songRowPlaybackKey.self] = newValue }
    }
    private struct FrontAMEntry_songPlaybackIndicatorsActiveKey: EnvironmentKey { static let defaultValue: Bool = true }
    public var songPlaybackIndicatorsActive: Bool {
        get { self[FrontAMEntry_songPlaybackIndicatorsActiveKey.self] }
        set { self[FrontAMEntry_songPlaybackIndicatorsActiveKey.self] = newValue }
    }
}

public extension FrontAMTrackPlayback {
    var frontAMObjectWillChange: AnyPublisher<Void, Never> {
        objectWillChange.map { _ in () }.eraseToAnyPublisher()
    }
}
