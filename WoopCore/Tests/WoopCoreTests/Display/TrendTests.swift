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
}
