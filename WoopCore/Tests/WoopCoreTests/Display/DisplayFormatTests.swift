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

    @Test func localStartDayUsesTheCyclesOwnTimezone() throws {
        // 2026-12-18 03:30 UTC is still 17 December for someone at UTC-8.
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let start = try #require(utc.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 3, minute: 30)))
        let day = DaySummary(id: 1, start: start, timezoneOffset: -8 * 3600)

        // Read the label in a calendar far from both, to prove the device's
        // current timezone does not shift the day.
        var tokyo = Calendar(identifier: .gregorian)
        tokyo.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))
        let label = tokyo.dateComponents([.year, .month, .day], from: day.localStartDay(calendar: tokyo))

        #expect(label.year == 2026)
        #expect(label.month == 12)
        #expect(label.day == 17)
    }
}
