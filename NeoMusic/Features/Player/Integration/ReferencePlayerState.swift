import Combine
import Foundation
import FrontAMPlayer

@MainActor final class NeoMusicPlaybackSource: PlayerPlaybackSource, ObservableObject {
    private let model: NowPlayingModel
    private var modelCancellable: AnyCancellable?
    private var forwardingScheduled = false
    private var lastForwarded: PresentationSnapshot

    /// The slice of model state the FrontAM player surfaces (mini bar,
    /// full player, queue) actually render. Everything on this source is
    /// a computed pass-through to `NowPlayingModel`, so without forwarding
    /// the model's `objectWillChange` this source — and therefore
    /// `PlayerState`, which forwards the source — never publishes, and
    /// views observing `PlayerState` never re-read `isPlaying` (the
    /// play/pause icon stayed frozen in both the mini bar and the full
    /// player while playback itself worked).
    ///
    /// Forwarding is filtered through this snapshot and coalesced to one
    /// send per main-runloop turn: the model publishes for many writes
    /// the player UI does not render (elapsed/seek position, applying
    /// state, pending play, callback wiring), and `PlayerState` is
    /// observed by `AppShell`, so forwarding every model publish would
    /// invalidate the whole tab tree per write and regress scroll perf.
    /// Progress is deliberately excluded — it is driven by the timeline
    /// anchor, not by republishing.
    private struct PresentationSnapshot: Equatable {
        let isPlaying: Bool
        let currentTrackID: String?
        let currentIndex: Int
        let queueCount: Int
        let queueRevision: UInt64
        let playbackGeneration: UInt64
        let isLoading: Bool
        let issue: String?
        /// Whole seconds: streaming duration refines sub-second as more
        /// of the file is probed, and each refinement forwarded a
        /// PlayerState publish (mini bar + hosted expanded player).
        /// Labels render mm:ss and progress reads the timeline anchor
        /// directly, so sub-second changes need no forward.
        let durationSeconds: Int
        let isShuffled: Bool
        let repeatMode: NowPlayingModel.RepeatMode
        let isCrossfadeEnabled: Bool
        let canPlayNext: Bool
        let queueContinues: Bool
        let canAutomaticallyContinue: Bool
        let isAutomaticContinuationEnabled: Bool
        let playbackSourceTitle: String?
        let hasVisualHandoff: Bool
        let historyVersion: NowPlayingHistory.Version

        @MainActor init(model: NowPlayingModel) {
            isPlaying = model.isPlaying
            currentTrackID = model.hasCurrent ? model.current.id : nil
            currentIndex = model.currentIndex
            queueCount = model.occurrences.count
            queueRevision = model.queueRevision
            playbackGeneration = model.playbackGeneration
            isLoading = model.isLoading
            issue = model.errorMessage
            durationSeconds = model.duration.isFinite ? Int(max(0, model.duration)) : 0
            isShuffled = model.isShuffled
            repeatMode = model.repeatMode
            isCrossfadeEnabled = model.isCrossfadeEnabled
            canPlayNext = model.canSkipForward
            queueContinues = model.queueContinues
            canAutomaticallyContinue = model.canAutomaticallyContinue
            isAutomaticContinuationEnabled = model.isAutomaticContinuationEnabled
            playbackSourceTitle = model.playbackSourceTitle
            hasVisualHandoff = model.presentedAutoMix != nil
            historyVersion = model.playbackHistoryVersion
        }
    }
    private var queuePresentation: (version: PlayerQueueVersion, entries: [PlayerQueueEntry])?
    private var historyPresentation: (version: NowPlayingHistory.Version, entries: [PlayerHistoryEntry])?
    private var tracksPresentation: (revision: UInt64, tracks: [PlayerTrack])?
    var tracks: [PlayerTrack] {
        let rev = model.queueRevision
        if let tracksPresentation, tracksPresentation.revision == rev { return tracksPresentation.tracks }
        let mapped = model.occurrences.map { Self.convert($0.song) }
        tracksPresentation = (rev, mapped)
        return mapped
    }
    var isPlaying: Bool {
        get { model.isPlaying }
        set { if model.isPlaying != newValue { model.togglePlayback() } }
    }
    var isLoading: Bool { model.isLoading }
    var issue: String? { model.errorMessage }
    var isCrossfadeEnabled: Bool { model.isCrossfadeEnabled }
    var canAutomaticallyContinue: Bool { model.canAutomaticallyContinue }
    var isAutomaticContinuationEnabled: Bool { model.isAutomaticContinuationEnabled }
    var automaticContinuationDescription: String {
        model.playbackSourceTitle.flatMap { $0.isEmpty ? nil : "来自\($0)" } ?? "接下来播放的歌曲"
    }
    var currentQueueIndex: Int { model.currentIndex }
    var playbackGeneration: UInt64 { model.playbackGeneration }
    var currentTrack: PlayerTrack? { item(at: currentQueueIndex)?.track }
    var duration: Double { model.duration }
    var progress: Double { model.liveElapsed }
    var timelineAnchor: PlayerTimelineAnchor {
        Self.convert(model.timelineAnchor)
    }
    var visualHandoff: PlayerVisualHandoff? {
        guard let (outgoing, handoff) = model.presentedAutoMix else { return nil }
        let destination = model.activeAutoMixDestination.flatMap { active in
            item(at: active.index).map { item in
                PlayerVisualHandoff.Destination(track: item.track, queueIndex: item.index,
                                                playbackGeneration: model.playbackGeneration &+ 1,
                                                timeline: Self.convert(active.timing.incomingTimeline))
            }
        }
        return PlayerVisualHandoff(outgoingTrack: Self.convert(outgoing), startedAt: handoff.startedAt,
                                   outgoingFraction: handoff.outgoingFraction, destination: destination)
    }
    private static func convert(_ anchor: PlaybackTimelineAnchor) -> PlayerTimelineAnchor {
        PlayerTimelineAnchor(baseElapsed: anchor.baseElapsed, hostTimestamp: anchor.hostTimestamp,
                             rate: anchor.rate, duration: anchor.duration)
    }
    var isShuffled: Bool { model.isShuffled }
    var repeatMode: PlayerRepeatMode { switch model.repeatMode { case .off: .off; case .all: .all; case .one: .one } }
    var canPlayNext: Bool { model.canSkipForward }
    private var previousIndex: Int {
        if currentQueueIndex > 0 { return currentQueueIndex - 1 }
        if repeatMode == .all && !model.queueContinues && count > 1 { return count - 1 }
        return -1
    }
    var canPlayPrevious: Bool {
        model.occurrences.indices.contains(previousIndex)
    }
    private var count: Int { model.occurrences.count }
    var previousInOrder: PlayerAdjacentTrack? { item(at: previousIndex) }
    var nextInOrder: PlayerAdjacentTrack? { item(at: currentQueueIndex + 1 < count ? currentQueueIndex + 1 : repeatMode == .all && !model.queueContinues ? 0 : -1) }
    var adjacentArtworkURLs: [URL] {
        let prevIdx = previousIndex
        let nextIdx = currentQueueIndex + 1 < count ? currentQueueIndex + 1 : (repeatMode == .all && !model.queueContinues ? 0 : -1)
        var result: [URL] = []
        if model.occurrences.indices.contains(prevIdx), let url = Self.coverURL(for: model.occurrences[prevIdx].song) {
            result.append(url)
        }
        if model.occurrences.indices.contains(nextIdx), let url = Self.coverURL(for: model.occurrences[nextIdx].song),
           result.first != url {
            result.append(url)
        }
        return result
    }
    var upcoming: [PlayerAdjacentTrack] {
        guard model.occurrences.indices.contains(currentQueueIndex) else { return [] }
        let indices = Array((currentQueueIndex + 1)..<count) + (repeatMode == .all && !model.queueContinues ? Array(0..<currentQueueIndex) : [])
        return indices.compactMap(item(at:))
    }

    var upcomingQueueVersion: PlayerQueueVersion {
        PlayerQueueVersion(revision: model.queueRevision, index: currentQueueIndex, repeatMode: repeatMode,
                             queueContinues: model.queueContinues)
    }

    var upcomingQueueEntries: [PlayerQueueEntry] {
        let version = upcomingQueueVersion
        if let queuePresentation, queuePresentation.version == version {
            return queuePresentation.entries
        }
        guard model.occurrences.indices.contains(currentQueueIndex) else {
            queuePresentation = (version, [])
            return []
        }
        let interval = PerformanceDiagnostics.begin("QueueProjection")
        defer { PerformanceDiagnostics.end("QueueProjection", interval) }
        var indices = Array(model.occurrences.indices.dropFirst(currentQueueIndex + 1).prefix(20))
        if repeatMode == .all && !model.queueContinues {
            indices.append(contentsOf: model.occurrences.indices.prefix(currentQueueIndex).prefix(20 - indices.count))
        }
        let entries = indices.compactMap { index -> PlayerQueueEntry? in
            guard model.occurrences.indices.contains(index) else { return nil }
            let entry = model.occurrences[index]
            let song = entry.song
            return PlayerQueueEntry(id: entry.id, queueIndex: index, artworkIdentity: song.artworkIdentity) {
                Self.convert(song)
            }
        }
        queuePresentation = (version, entries)
        return entries
    }

    var playbackHistory: [PlayerHistoryEntry] {
        let version = model.playbackHistoryVersion
        if let historyPresentation, historyPresentation.version == version { return historyPresentation.entries }
        let entries = model.playbackHistory.map { event in
            let song = event.song
            return PlayerHistoryEntry(id: event.id, artworkIdentity: song.artworkIdentity) {
                Self.convert(song)
            }
        }
        historyPresentation = (version, entries)
        return entries
    }

    init(model: NowPlayingModel) {
        self.model = model
        lastForwarded = PresentationSnapshot(model: model)
        // `objectWillChange` fires in `willSet`, before the new value
        // lands, so delivery is deferred and bursts within one runloop
        // turn (a track change writes occurrences, index, generation,
        // isPlaying, ...) coalesce into a single send — same pattern as
        // `CompatObservation.forward`.
        modelCancellable = model.objectWillChange.sink { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.forwardingScheduled else { return }
                self.forwardingScheduled = true
                Task { @MainActor in
                    self.forwardingScheduled = false
                    self.forwardIfPresentationChanged()
                }
            }
        }
    }

    private func forwardIfPresentationChanged() {
        let snapshot = PresentationSnapshot(model: model)
        guard snapshot != lastForwarded else { return }
        lastForwarded = snapshot
        objectWillChange.send()
    }
    private func item(at index: Int) -> PlayerAdjacentTrack? {
        guard model.occurrences.indices.contains(index) else { return nil }
        return .init(index: index, track: Self.convert(model.occurrences[index].song))
    }
    func togglePlayback() { guard currentTrack != nil else { return }; isPlaying.toggle() }
    func seek(to value: Double) { guard value.isFinite else { return }; model.elapsed = min(duration, max(0, value)) }
    func seekPresentedProgress(to value: Double) {
        guard value.isFinite else { return }
        if let destination = model.activeAutoMixDestination {
            model.select(destination.index, at: min(destination.timing.incomingTimeline.duration, max(0, value)))
        } else {
            seek(to: value)
        }
    }
    func next() { model.skipForward() }
    func previous() { model.skipBackward() }
    func skip(toQueueIndex index: Int) { model.select(index) }
    func playFromQueue(at index: Int) { skip(toQueueIndex: index); isPlaying = currentTrack != nil }
    func playFromHistory(_ eventID: UUID) { model.playFromHistory(eventID) }
    func clearPlaybackHistory() { model.clearPlaybackHistory() }
    func enqueue(_ track: PlayerTrack, next: Bool) {
        guard let song = model.occurrences.first(where: { $0.song.id == track.id })?.song else { return }
        if next { model.insertNext([song]) } else { model.appendLater([song]) }
    }
    func enqueueHistoryEvent(_ eventID: UUID, next: Bool) -> Bool {
        guard let event = model.playbackHistory.first(where: { $0.id == eventID }) else { return false }
        if next { model.insertNext([event.song]) } else { model.appendLater([event.song]) }
        return true
    }
    func toggleShuffle() { model.isShuffled.toggle() }
    func cycleRepeatMode() { model.cycleRepeat() }
    func toggleCrossfade() { model.toggleCrossfade() }
    func toggleAutomaticContinuation() { model.toggleAutomaticContinuation() }
    func moveUpcomingQueueItems(fromOffsets source: IndexSet, toOffset destination: Int) {
        model.reorderUpcoming(indices: upcomingQueueEntries.map(\.queueIndex), fromOffsets: source, toOffset: destination)
    }
    func removeFromQueue(at index: Int) {
        model.removeQueueEntry(at: index)
    }
    private static func coverURL(for song: LibrarySongItem) -> URL? {
        if let url = song.artworkURL { return url }
        if case .file(let url) = song.artwork { return url }
        return nil
    }
    private static func convert(_ song: LibrarySongItem) -> PlayerTrack {
        .init(id: song.id, title: song.title, artists: song.artist, albumTitle: song.album,
              coverURL: coverURL(for: song), duration: Double(song.duration), artworkLoadID: song.artwork.loadID)
    }
}

extension PlayerState {
    convenience init(model: NowPlayingModel) { self.init(source: NeoMusicPlaybackSource(model: model)) }
}
