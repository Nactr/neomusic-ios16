import Foundation

@globalActor
actor PlaybackAudioActor {
    static let shared = PlaybackAudioActor()

    private let executor = PlaybackAudioSerialExecutor()

    nonisolated var unownedExecutor: UnownedSerialExecutor {
        executor.asUnownedSerialExecutor()
    }
}

private final class PlaybackAudioSerialExecutor: SerialExecutor, @unchecked Sendable {
    // AVAudioPlayerNode.stop waits synchronously on a default-QoS worker.
    // Keep control jobs at that QoS, independent of the caller. Audio rendering
    // runs on the engine's separate real-time thread.
    // iOS 16: DispatchSerialQueue/ExecutorJob are iOS 17+, so use a plain
    // serial DispatchQueue (serial by default) and the UnownedJob enqueue.
    private let queue = DispatchQueue(
        label: "com.neomusic.playback.audio",
        qos: .default
    )

    func enqueue(_ job: UnownedJob) {
        queue.async(qos: .default, flags: .enforceQoS) {
            job.runSynchronously(on: self.asUnownedSerialExecutor())
        }
    }

    func asUnownedSerialExecutor() -> UnownedSerialExecutor {
        UnownedSerialExecutor(ordinary: self)
    }
}
