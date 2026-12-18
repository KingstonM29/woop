import Foundation
import WoopCore

/// Made-up days so every screen can be built and looked at before the WHOOP
/// API client exists, and in the Simulator. None of these numbers come from a
/// real person.
struct SampleDaySource: DaySource {
    let isSample = true

    func loadDays() async throws -> [DaySummary] {
        SampleData.days(count: 30, endingAt: .now)
    }
}

enum SampleData {
    /// `count` consecutive days, newest first. The same day index always gets
    /// the same numbers, so screens do not jump around between refreshes.
    static func days(count: Int, endingAt end: Date, calendar: Calendar = .current) -> [DaySummary] {
        let offset = calendar.timeZone.secondsFromGMT(for: end)
        let wakeToday = calendar.date(bySettingHour: 7, minute: 0, second: 0, of: end) ?? end

        return (0..<count).map { daysAgo in
            let start = calendar.date(byAdding: .day, value: -daysAgo, to: wakeToday) ?? wakeToday
            let wobble = Double((daysAgo * 37) % 11) / 10.0  // 0.0 ... 1.0

            // Show one unfinished day and one unscorable day so those states
            // are visible in History.
            if daysAgo == 9 {
                return DaySummary(
                    id: 1000 - daysAgo, start: start, timezoneOffset: offset,
                    recoveryState: .unscorable, sleepState: .unscorable, steps: nil
                )
            }

            return DaySummary(
                id: 1000 - daysAgo,
                start: start,
                timezoneOffset: offset,
                recoveryState: .scored,
                recoveryPercent: 45 + Int(wobble * 45),
                restingHeartRate: 52 + Int(wobble * 8),
                hrvMilliseconds: 48 + wobble * 30,
                sleepState: .scored,
                sleep: SleepStages(
                    rem: (80 + wobble * 40) * 60,
                    deep: (70 + wobble * 30) * 60,
                    light: (200 + wobble * 60) * 60,
                    awake: (12 + wobble * 20) * 60
                ),
                steps: 5200 + Int(wobble * 6400)
            )
        }
    }

    /// A day WHOOP has not finished scoring, for previews.
    static var pendingDay: DaySummary {
        DaySummary(
            id: 2000, start: .now, timezoneOffset: 0,
            recoveryState: .pending, sleepState: .pending, steps: 312
        )
    }
}
