import Foundation
import Testing
@testable import WoopCore

@Suite struct TrendTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    /// A day starting at `hour`:00 UTC on the given day of December 2026.
    private func day(_ dayOfMonth: Int, hour: Int = 7, id: Int? = nil, steps: Int?) -> DaySummary {
        let start = utc.date(from: DateComponents(year: 2026, month: 12, day: dayOfMonth, hour: hour))!
        return DaySummary(id: id ?? dayOfMonth, start: start, timezoneOffset: 0, steps: steps)
    }

    private func stepPoints(_ days: [DaySummary]) -> [TrendPoint] {
        Trend.points(from: days, calendar: utc) { $0.steps.map(Double.init) }
    }

    @Test func emptyInGivesNoPoints() {
        #expect(stepPoints([]).isEmpty)
    }

    @Test func pointsAreOldestFirstWhateverTheInputOrder() {
        let points = stepPoints([day(12, steps: 300), day(10, steps: 100), day(11, steps: 200)])
        #expect(points.map(\.value) == [100, 200, 300])
    }

    @Test func backToBackDaysShareARun() {
        let points = stepPoints([day(10, steps: 1), day(11, steps: 2), day(12, steps: 3)])
        #expect(points.map(\.run) == [0, 0, 0])
    }

    @Test func aDayWithNoValueLeavesAGapAndStartsANewRun() {
        let points = stepPoints([day(10, steps: 1), day(11, steps: nil), day(12, steps: 3), day(13, steps: 4)])
        #expect(points.map(\.value) == [1, 3, 4])
        #expect(points.map(\.run) == [0, 1, 1])
    }

    @Test func aMissingDayAlsoStartsANewRun() {
        let points = stepPoints([day(10, steps: 1), day(13, steps: 4)])
        #expect(points.map(\.run) == [0, 1])
    }

    @Test func pointsSitAtLocalMidnight() {
        let points = stepPoints([day(10, hour: 7, steps: 1)])
        let midnight = utc.date(from: DateComponents(year: 2026, month: 12, day: 10))!
        #expect(points.first?.day == midnight)
    }

    @Test func twoCyclesOnOneDayKeepTheLaterOne() {
        let points = stepPoints([
            day(10, hour: 1, id: 1, steps: 111),
            day(10, hour: 23, id: 2, steps: 222),
        ])
        #expect(points.map(\.value) == [222])
    }

    // MARK: Wake time

    /// A night: asleep at 23:00 UTC the evening before `dayOfMonth`, awake at
    /// 07:00 on it.
    private func night(wakingOn dayOfMonth: Int, steps: Int?) -> DaySummary {
        let wake = utc.date(from: DateComponents(year: 2026, month: 12, day: dayOfMonth, hour: 7))!
        return DaySummary(
            id: dayOfMonth, start: wake.addingTimeInterval(-8 * 3600), timezoneOffset: 0,
            steps: steps, wakeTime: wake
        )
    }

    @Test func aPointSitsOnTheDayTheOwnerWokeUp() {
        let points = stepPoints([night(wakingOn: 10, steps: 1)])
        let midnight = utc.date(from: DateComponents(year: 2026, month: 12, day: 10))!
        #expect(points.map(\.day) == [midnight])
    }

    @Test func nightsInARowShareARunEvenWhenOneStartedAfterMidnight() {
        // The night before the 11th began after midnight, at 00:30 on the
        // 11th, and the next one at 23:00 that same evening. By start date
        // the 11th and 12th would both be the 11th and the 10th would be the
        // 9th. By wake date they are simply three days in a row.
        let lateNight = DaySummary(
            id: 11,
            start: utc.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 0, minute: 30))!,
            timezoneOffset: 0, steps: 2,
            wakeTime: utc.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 8))!
        )
        let points = stepPoints([night(wakingOn: 10, steps: 1), lateNight, night(wakingOn: 12, steps: 3)])
        #expect(points.map(\.value) == [1, 2, 3])
        #expect(points.map(\.run) == [0, 0, 0])
    }

    @Test func aDayWithoutAWakeTimeSitsOnTheDayItsCycleStarted() {
        let points = stepPoints([night(wakingOn: 10, steps: 1), day(11, hour: 7, steps: 2)])
        #expect(points.map(\.value) == [1, 2])
        #expect(points.map(\.run) == [0, 0])
    }

    @Test func twoCyclesLabelledWithOneDayKeepTheLaterOne() {
        // Woke on the 10th, then a cycle with no sleep recorded that started
        // late on the 10th. Both are labelled the 10th; the later one wins,
        // whichever order they arrive in.
        let woke = night(wakingOn: 10, steps: 111)
        let noSleep = day(10, hour: 23, id: 2, steps: 222)
        #expect(stepPoints([woke, noSleep]).map(\.value) == [222])
        #expect(stepPoints([noSleep, woke]).map(\.value) == [222])

        // Judged by the wake time, not the cycle start: this cycle started
        // before `earlyStart` but its owner woke after it.
        let earlyStart = day(10, hour: 1, id: 3, steps: 333)
        #expect(stepPoints([earlyStart, woke]).map(\.value) == [111])
        #expect(stepPoints([woke, earlyStart]).map(\.value) == [111])
    }
}
