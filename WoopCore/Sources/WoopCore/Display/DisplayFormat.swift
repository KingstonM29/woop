import Foundation

/// Turns raw numbers into the text the screens show. Kept out of the views so
/// it can be tested from the command line.
public enum DisplayFormat {
    /// "7h 12m", "45m", "0m". Rounds to the nearest minute.
    public static func duration(_ seconds: TimeInterval) -> String {
        let totalMinutes = Int((max(0, seconds) / 60).rounded())
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        return hours > 0 ? "\(hours)h \(minutes)m" : "\(minutes)m"
    }

    /// "8,412" in the given locale.
    public static func steps(_ count: Int, locale: Locale = .current) -> String {
        count.formatted(.number.locale(locale))
    }

    /// "68%"
    public static func percent(_ value: Int) -> String {
        "\(value)%"
    }

    /// HRV to the nearest millisecond, without a unit: "61".
    public static func hrv(_ milliseconds: Double) -> String {
        "\(Int(milliseconds.rounded()))"
    }

    /// What to show in place of a number WHOOP has not produced.
    public static func placeholder(for state: ScoreState?) -> String {
        switch state {
        case .pending: "WHOOP is still processing"
        case .scored, .unscorable, nil: "–"
        }
    }
}

extension DaySummary {
    /// The moment that decides which day this cycle is: when the owner woke
    /// up, or the cycle's start if WHOOP gave no wake time.
    ///
    /// A cycle starts on falling asleep, usually late the evening before, so
    /// its start alone would label most days one date early.
    var dayMoment: Date { wakeTime ?? start }

    /// The calendar day this cycle is labelled with: the date the owner woke
    /// up on (or, without a wake time, the date the cycle started), in the
    /// timezone the owner was in at the time, as a date in the given
    /// calendar. Using the cycle's own timezone means travelling does not
    /// shift old days.
    public func localDay(calendar: Calendar = .current) -> Date {
        var cycleCalendar = Calendar(identifier: .gregorian)
        cycleCalendar.timeZone = TimeZone(secondsFromGMT: timezoneOffset) ?? .gmt
        let parts = cycleCalendar.dateComponents([.year, .month, .day], from: dayMoment)
        return calendar.date(from: parts) ?? dayMoment
    }
}
