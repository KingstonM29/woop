import Foundation

/// One minute of heart rate, summarised. The strap sends a reading about once
/// a second; saving one row a minute keeps a month of history small.
public struct HeartRateMinute: Hashable, Codable, Sendable {
    /// The start of the minute.
    public var start: Date
    public var minimum: Int
    public var maximum: Int
    public var average: Double
    /// How many readings went into this minute.
    public var sampleCount: Int

    public init(start: Date, minimum: Int, maximum: Int, average: Double, sampleCount: Int) {
        self.start = start
        self.minimum = minimum
        self.maximum = maximum
        self.average = average
        self.sampleCount = sampleCount
    }
}

/// Collects readings and hands back a finished `HeartRateMinute` each time
/// the clock moves into a new minute.
public struct HeartRateMinuteAccumulator: Sendable {
    private struct Running: Sendable {
        var start: Date
        var minimum: Int
        var maximum: Int
        var sum: Int
        var count: Int

        var minute: HeartRateMinute {
            HeartRateMinute(
                start: start,
                minimum: minimum,
                maximum: maximum,
                average: Double(sum) / Double(count),
                sampleCount: count
            )
        }
    }

    private var running: Running?

    public init() {}

    /// Adds a reading. Returns the previous minute if this reading is the
    /// first of a later one, otherwise nil. A reading from before the minute
    /// being collected is ignored.
    public mutating func add(_ sample: HeartRateSample) -> HeartRateMinute? {
        let start = Self.minuteStart(of: sample.time)
        let bpm = sample.beatsPerMinute

        guard var current = running else {
            running = Running(start: start, minimum: bpm, maximum: bpm, sum: bpm, count: 1)
            return nil
        }

        if start < current.start { return nil }

        if start == current.start {
            current.minimum = min(current.minimum, bpm)
            current.maximum = max(current.maximum, bpm)
            current.sum += bpm
            current.count += 1
            running = current
            return nil
        }

        running = Running(start: start, minimum: bpm, maximum: bpm, sum: bpm, count: 1)
        return current.minute
    }

    /// The minute being collected so far, left in place.
    public var current: HeartRateMinute? { running?.minute }

    /// Hands back the minute being collected, even if it is not over, and
    /// starts afresh. Call this when the strap disconnects.
    public mutating func finish() -> HeartRateMinute? {
        defer { running = nil }
        return running?.minute
    }

    static func minuteStart(of time: Date) -> Date {
        Date(timeIntervalSince1970: (time.timeIntervalSince1970 / 60).rounded(.down) * 60)
    }
}
