import Foundation
import Testing
@testable import WoopCore

@Suite struct DisplayFormatTests {
    @Test func durationShowsHoursAndMinutes() {
        #expect(DisplayFormat.duration(7 * 3600 + 12 * 60) == "7h 12m")
    }

    @Test func durationUnderAnHourShowsMinutesOnly() {
        #expect(DisplayFormat.duration(17 * 60) == "17m")
    }

    @Test func durationKeepsZeroMinutesAfterHours() {
        #expect(DisplayFormat.duration(2 * 3600) == "2h 0m")
    }

    @Test func durationRoundsToNearestMinute() {
        #expect(DisplayFormat.duration(89) == "1m")
        #expect(DisplayFormat.duration(91) == "2m")
        // 59m 40s rounds up into the next hour rather than showing "60m".
        #expect(DisplayFormat.duration(59 * 60 + 40) == "1h 0m")
    }

    @Test func durationTreatsNegativeAsZero() {
        #expect(DisplayFormat.duration(-30) == "0m")
    }

    @Test func stepsUsesGroupingSeparator() {
        #expect(DisplayFormat.steps(8412, locale: Locale(identifier: "en_US")) == "8,412")
    }

    @Test func percentAndHRV() {
        #expect(DisplayFormat.percent(68) == "68%")
        #expect(DisplayFormat.hrv(60.6) == "61")
    }

    @Test func placeholderExplainsPendingOnly() {
        #expect(DisplayFormat.placeholder(for: .pending) == "WHOOP is still processing")
        #expect(DisplayFormat.placeholder(for: .unscorable) == "–")
        #expect(DisplayFormat.placeholder(for: nil) == "–")
    }

    @Test func sleepStagesAsleepExcludesAwake() {
        let stages = SleepStages(rem: 100, deep: 200, light: 300, awake: 50)
        #expect(stages.asleep == 600)
    }

    // MARK: Which day a cycle is

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    /// A time in December 2026, UTC.
    private func december(_ day: Int, hour: Int, minute: Int = 0) throws -> Date {
        try #require(utc.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)))
    }

    /// The day of the month the cycle is labelled with, read in a calendar
    /// far from the cycle's own timezone, to prove the device's current
    /// timezone does not shift the day.
    private func labelledDay(_ day: DaySummary) throws -> DateComponents {
        var tokyo = Calendar(identifier: .gregorian)
        tokyo.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))
        return tokyo.dateComponents([.year, .month, .day], from: day.localDay(calendar: tokyo))
    }

    @Test func aDayIsLabelledWithTheDateTheOwnerWokeUp() throws {
        // Asleep at 23:00 on the 14th, awake at 06:45 on the 15th, at UTC+0.
        // The day lived is the 15th, though the cycle started on the 14th.
        let day = DaySummary(
            id: 1, start: try december(14, hour: 23), timezoneOffset: 0,
            wakeTime: try december(15, hour: 6, minute: 45)
        )
        #expect(try labelledDay(day) == DateComponents(year: 2026, month: 12, day: 15))
    }

    @Test func fallingAsleepAfterMidnightKeepsTheSameDate() throws {
        let day = DaySummary(
            id: 1, start: try december(15, hour: 0, minute: 40), timezoneOffset: 0,
            wakeTime: try december(15, hour: 8)
        )
        #expect(try labelledDay(day) == DateComponents(year: 2026, month: 12, day: 15))
    }

    @Test func theWakeDateIsReadInTheCyclesOwnTimezone() throws {
        // Asleep 22:30 on the 16th and awake 06:30 on the 17th for someone at
        // UTC-8. In UTC both times fall on the 17th (06:30 and 14:30).
        let day = DaySummary(
            id: 1, start: try december(17, hour: 6, minute: 30), timezoneOffset: -8 * 3600,
            wakeTime: try december(17, hour: 14, minute: 30)
        )
        #expect(try labelledDay(day) == DateComponents(year: 2026, month: 12, day: 17))

        // At UTC+10 the same kind of night wakes on the 18th locally while
        // it is still the 17th in UTC.
        let east = DaySummary(
            id: 2, start: try december(17, hour: 13), timezoneOffset: 10 * 3600,
            wakeTime: try december(17, hour: 20, minute: 30)
        )
        #expect(try labelledDay(east) == DateComponents(year: 2026, month: 12, day: 18))
    }

    @Test func withoutAWakeTimeADayIsLabelledWithTheDateTheCycleStarted() throws {
        // 2026-12-18 03:30 UTC is still 17 December for someone at UTC-8.
        let day = DaySummary(id: 1, start: try december(18, hour: 3, minute: 30), timezoneOffset: -8 * 3600)
        #expect(try labelledDay(day) == DateComponents(year: 2026, month: 12, day: 17))
    }
}
