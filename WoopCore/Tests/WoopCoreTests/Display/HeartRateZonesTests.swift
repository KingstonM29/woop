import Foundation
import Testing
@testable import WoopCore

@Suite struct HeartRateZonesTests {
    /// Resting 60 and maximum 190 leave a reserve of 130, so the zones start
    /// at 50%, 60%, 70%, 80% and 90% of it above resting.
    let zones = HeartRateZones(resting: 60, maximum: 190)!

    @Test func eachZoneStartsATenthOfTheReserveHigher() {
        #expect((1...5).map(zones.lowerBound(of:)) == [125, 138, 151, 164, 177])
    }

    @Test(arguments: [
        (59, nil), (124, nil),
        (125, 1), (137, 1),
        (138, 2), (150, 2),
        (151, 3), (163, 3),
        (164, 4), (176, 4),
        (177, 5), (190, 5),
        // Above the maximum the owner entered is still the top zone.
        (205, 5),
    ] as [(Int, Int?)])
    func placesAHeartRateInItsZone(beatsPerMinute: Int, zone: Int?) {
        #expect(zones.zone(for: beatsPerMinute) == zone)
    }

    @Test func refusesNumbersThatCannotBeRight() {
        #expect(HeartRateZones(resting: 60, maximum: 90) == nil)
        #expect(HeartRateZones(resting: 60, maximum: 260) == nil)
        #expect(HeartRateZones(resting: 20, maximum: 190) == nil)
        #expect(HeartRateZones(resting: 130, maximum: 150) == nil)
        #expect(HeartRateZones(resting: 45, maximum: 185) != nil)
    }

    @Test func everyZoneHasAName() {
        #expect(Set((1...5).map(HeartRateZones.name(of:))).count == 5)
    }
}

@Suite struct HeartRateSummaryTests {
    let zones = HeartRateZones(resting: 60, maximum: 190)!

    func minute(_ index: Int, average: Double, low: Int, high: Int, samples: Int = 60) -> HeartRateMinute {
        HeartRateMinute(
            start: Date(timeIntervalSince1970: Double(index) * 60),
            minimum: low, maximum: high, average: average, sampleCount: samples
        )
    }

    @Test func nothingRecordedGivesNoSummary() {
        #expect(HeartRateSummary(minutes: [], zones: zones) == nil)
    }

    @Test func findsTheLowestAndHighestReading() {
        let summary = HeartRateSummary(
            minutes: [minute(0, average: 70, low: 64, high: 78), minute(1, average: 130, low: 110, high: 142)],
            zones: nil
        )
        #expect(summary?.lowest == 64)
        #expect(summary?.highest == 142)
    }

    @Test func averagesByReadingsNotByMinutes() {
        // A minute cut short by a drop-out counts for less.
        let summary = HeartRateSummary(
            minutes: [minute(0, average: 60, low: 60, high: 60, samples: 60), minute(1, average: 120, low: 120, high: 120, samples: 20)],
            zones: nil
        )
        #expect(summary?.average == 75)
    }

    @Test func countsMinutesInEachZone() {
        let summary = HeartRateSummary(
            minutes: [
                minute(0, average: 70, low: 66, high: 75),
                minute(1, average: 126, low: 120, high: 131),
                minute(2, average: 130.4, low: 126, high: 136),
                minute(3, average: 152, low: 149, high: 158),
                minute(4, average: 180, low: 176, high: 186),
            ],
            zones: zones
        )
        #expect(summary?.minutesInZone == [2, 0, 1, 0, 1])
    }

    @Test func withoutZonesThereIsNoZoneTime() {
        let summary = HeartRateSummary(minutes: [minute(0, average: 150, low: 140, high: 160)], zones: nil)
        #expect(summary?.minutesInZone.isEmpty == true)
    }
}
