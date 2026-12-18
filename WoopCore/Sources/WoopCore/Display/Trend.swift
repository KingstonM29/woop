import Foundation

/// One day's value on a History chart.
public struct TrendPoint: Equatable, Identifiable, Sendable {
    public var id: Date { day }
    /// The local calendar day, at midnight.
    public let day: Date
    public let value: Double
    /// Points on back-to-back days share a run number. A missing day starts a
    /// new run, so a line can break there instead of bridging the gap.
    public let run: Int

    public init(day: Date, value: Double, run: Int) {
        self.day = day
        self.value = value
        self.run = run
    }
}

public enum Trend {
    /// Turns days into chart points, oldest first. Days where `value` returns
    /// nil are left out, which shows as a gap rather than a zero. If two
    /// cycles start on the same local day, the later one wins.
    public static func points(
        from days: [DaySummary],
        calendar: Calendar = .current,
        value: (DaySummary) -> Double?
    ) -> [TrendPoint] {
        var latestByDay: [Date: (start: Date, value: Double)] = [:]
        for day in days {
            guard let number = value(day) else { continue }
            let key = calendar.startOfDay(for: day.localStartDay(calendar: calendar))
            if let existing = latestByDay[key], existing.start >= day.start { continue }
            latestByDay[key] = (day.start, number)
        }

        var points: [TrendPoint] = []
        var run = 0
        var previous: Date?
        for key in latestByDay.keys.sorted() {
            if let previous {
                let gap = calendar.dateComponents([.day], from: previous, to: key).day ?? 0
                if gap != 1 { run += 1 }
            }
            points.append(TrendPoint(day: key, value: latestByDay[key]!.value, run: run))
            previous = key
        }
        return points
    }
}
