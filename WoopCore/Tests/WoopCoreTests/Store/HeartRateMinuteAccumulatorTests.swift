import Foundation
import Testing
@testable import WoopCore

@Suite struct HeartRateMinuteAccumulatorTests {
    /// A whole number of minutes since 1970, so minute boundaries are easy
    /// to reason about.
    private let base = Date(timeIntervalSince1970: 30_000_000 * 60)

    private func sample(_ secondsIn: TimeInterval, _ bpm: Int) -> HeartRateSample {
        HeartRateSample(time: base.addingTimeInterval(secondsIn), beatsPerMinute: bpm)
    }

    @Test func readingsInTheSameMinuteReturnNothingYet() {
        var accumulator = HeartRateMinuteAccumulator()
        #expect(accumulator.add(sample(0, 60)) == nil)
        #expect(accumulator.add(sample(30, 70)) == nil)
        #expect(accumulator.add(sample(59.9, 80)) == nil)
    }

    @Test func aReadingInTheNextMinuteReturnsTheFinishedOne() {
        var accumulator = HeartRateMinuteAccumulator()
        _ = accumulator.add(sample(0, 60))
        _ = accumulator.add(sample(20, 72))
        _ = accumulator.add(sample(40, 66))
        let finished = accumulator.add(sample(60, 90))

        #expect(finished == HeartRateMinute(start: base, minimum: 60, maximum: 72, average: 66, sampleCount: 3))
    }

    @Test func theNewMinuteStartsWithTheReadingThatOpenedIt() {
        var accumulator = HeartRateMinuteAccumulator()
        _ = accumulator.add(sample(0, 60))
        _ = accumulator.add(sample(60, 90))
        let second = accumulator.finish()

        #expect(second == HeartRateMinute(
            start: base.addingTimeInterval(60), minimum: 90, maximum: 90, average: 90, sampleCount: 1
        ))
    }

    @Test func minuteStartsAreRoundedDownToTheMinute() {
        var accumulator = HeartRateMinuteAccumulator()
        _ = accumulator.add(sample(45.5, 60))
        #expect(accumulator.finish()?.start == base)
    }

    @Test func aGapOfSeveralMinutesStillReturnsOnlyTheFinishedMinute() {
        var accumulator = HeartRateMinuteAccumulator()
        _ = accumulator.add(sample(10, 60))
        let finished = accumulator.add(sample(600, 75))
        #expect(finished?.start == base)
        #expect(accumulator.finish()?.start == base.addingTimeInterval(600))
    }

    @Test func aReadingFromAnEarlierMinuteIsIgnored() {
        var accumulator = HeartRateMinuteAccumulator()
        _ = accumulator.add(sample(60, 70))
        #expect(accumulator.add(sample(10, 200)) == nil)
        #expect(accumulator.finish() == HeartRateMinute(
            start: base.addingTimeInterval(60), minimum: 70, maximum: 70, average: 70, sampleCount: 1
        ))
    }

    @Test func finishOnAnEmptyAccumulatorReturnsNothing() {
        var accumulator = HeartRateMinuteAccumulator()
        #expect(accumulator.finish() == nil)
    }

    @Test func finishClearsWhatWasCollected() {
        var accumulator = HeartRateMinuteAccumulator()
        _ = accumulator.add(sample(0, 60))
        _ = accumulator.finish()
        #expect(accumulator.finish() == nil)
    }

    @Test func currentShowsTheMinuteSoFarWithoutEndingIt() {
        var accumulator = HeartRateMinuteAccumulator()
        #expect(accumulator.current == nil)

        let start = Date(timeIntervalSince1970: 600)
        _ = accumulator.add(HeartRateSample(time: start, beatsPerMinute: 60))
        _ = accumulator.add(HeartRateSample(time: start.addingTimeInterval(1), beatsPerMinute: 70))
        #expect(accumulator.current?.sampleCount == 2)
        #expect(accumulator.current?.average == 65)

        _ = accumulator.add(HeartRateSample(time: start.addingTimeInterval(2), beatsPerMinute: 80))
        #expect(accumulator.current?.sampleCount == 3)
        #expect(accumulator.finish()?.sampleCount == 3)
    }
}
