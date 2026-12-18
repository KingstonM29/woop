import Foundation
import Testing
@testable import WoopCore

@Suite struct RecentHeartRateTests {
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    private func sample(_ secondsIn: TimeInterval, _ bpm: Int) -> HeartRateSample {
        HeartRateSample(time: base.addingTimeInterval(secondsIn), beatsPerMinute: bpm)
    }

    @Test func startsEmpty() {
        let recent = RecentHeartRate()
        #expect(recent.current == nil)
        #expect(recent.chartRange == nil)
        #expect(recent.timeRange == nil)
    }

    @Test func currentIsTheNewestReading() {
        var recent = RecentHeartRate()
        recent.append(sample(0, 60))
        recent.append(sample(1, 64))
        #expect(recent.current == 64)
    }

    @Test func dropsReadingsOlderThanTheWindow() {
        var recent = RecentHeartRate(window: 10)
        recent.append(sample(0, 60))
        recent.append(sample(5, 61))
        recent.append(sample(10, 62))  // exactly at the edge: 0s is kept
        #expect(recent.samples.map(\.beatsPerMinute) == [60, 61, 62])
        recent.append(sample(11, 63))  // 0s now falls outside
        #expect(recent.samples.map(\.beatsPerMinute) == [61, 62, 63])
    }

    @Test func aLongGapClearsEverythingOlder() {
        var recent = RecentHeartRate(window: 10)
        recent.append(sample(0, 60))
        recent.append(sample(1, 61))
        recent.append(sample(500, 70))
        #expect(recent.samples.map(\.beatsPerMinute) == [70])
    }

    @Test func ignoresAReadingOlderThanTheNewest() {
        var recent = RecentHeartRate()
        recent.append(sample(10, 60))
        recent.append(sample(5, 99))
        #expect(recent.samples.map(\.beatsPerMinute) == [60])
    }

    @Test func timeRangeCoversTheWholeWindow() {
        var recent = RecentHeartRate(window: 300)
        recent.append(sample(20, 60))
        #expect(recent.timeRange == base.addingTimeInterval(-280)...base.addingTimeInterval(20))
    }

    @Test func chartRangeIsNeverTighterThanThirtyBeats() {
        var recent = RecentHeartRate()
        recent.append(sample(0, 70))
        recent.append(sample(1, 72))
        let range = try! #require(recent.chartRange)
        #expect(range.upperBound - range.lowerBound == 30)
        #expect(range.contains(70) && range.contains(72))
    }

    @Test func chartRangePadsAWideSwing() {
        var recent = RecentHeartRate()
        recent.append(sample(0, 60))
        recent.append(sample(1, 150))
        #expect(recent.chartRange == 55...155)
    }

    @Test func removeAllEmptiesIt() {
        var recent = RecentHeartRate()
        recent.append(sample(0, 60))
        recent.removeAll()
        #expect(recent.samples.isEmpty)
    }
}
