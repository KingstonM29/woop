import Foundation

/// The last few minutes of heart rate readings, for the Live screen's chart.
/// Older readings fall off the back as new ones arrive.
public struct RecentHeartRate: Equatable, Sendable {
    /// How much history to keep, in seconds.
    public let window: TimeInterval
    /// Oldest first.
    public private(set) var samples: [HeartRateSample] = []

    public init(window: TimeInterval = 5 * 60) {
        self.window = window
    }

    /// The newest reading, if any.
    public var current: Int? { samples.last?.beatsPerMinute }

    /// Adds a reading and drops anything older than the window. A reading
    /// that is older than the newest one already held is ignored.
    public mutating func append(_ sample: HeartRateSample) {
        if let last = samples.last, sample.time < last.time { return }
        samples.append(sample)
        let cutoff = sample.time.addingTimeInterval(-window)
        if let firstKept = samples.firstIndex(where: { $0.time >= cutoff }), firstKept > 0 {
            samples.removeFirst(firstKept)
        }
    }

    public mutating func removeAll() {
        samples.removeAll()
    }

    /// The time span the chart should cover: the full window ending at the
    /// newest reading, so the line grows in from the right.
    public var timeRange: ClosedRange<Date>? {
        guard let newest = samples.last?.time else { return nil }
        return newest.addingTimeInterval(-window)...newest
    }

    /// A vertical range for the chart with some room above and below, and
    /// never so tight that a steady heart rate looks like a wild swing.
    public var chartRange: ClosedRange<Int>? {
        guard let low = samples.map(\.beatsPerMinute).min(),
              let high = samples.map(\.beatsPerMinute).max() else { return nil }
        let minimumSpan = 30
        let padding = 5
        var lower = low - padding
        var upper = high + padding
        let shortfall = minimumSpan - (upper - lower)
        if shortfall > 0 {
            lower -= shortfall / 2
            upper += shortfall - shortfall / 2
        }
        return max(0, lower)...upper
    }
}
