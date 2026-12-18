import Foundation
import WoopCore

/// A pretend strap: it "connects" after a moment and then sends a gently
/// wandering heart rate once a second. Lets the Live screen be built and
/// looked at in the Simulator, which has no Bluetooth.
struct SampleStrapSource: StrapSource {
    let isSample = true

    func events() -> AsyncStream<StrapEvent> {
        AsyncStream { continuation in
            let task = Task {
                continuation.yield(.state(.searching))
                try? await Task.sleep(for: .seconds(1))
                continuation.yield(.state(.connecting))
                try? await Task.sleep(for: .milliseconds(600))
                continuation.yield(.state(.connected))

                var bpm = 68
                while !Task.isCancelled {
                    bpm = min(max(bpm + Int.random(in: -2...2), 55), 95)
                    continuation.yield(.sample(HeartRateSample(time: .now, beatsPerMinute: bpm)))
                    try? await Task.sleep(for: .seconds(1))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
