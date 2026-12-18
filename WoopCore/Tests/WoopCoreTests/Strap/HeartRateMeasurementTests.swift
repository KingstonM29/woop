import Foundation
import Testing
@testable import WoopCore

@Suite struct HeartRateMeasurementTests {
    @Test func parsesEightBitValue() {
        let reading = HeartRateMeasurement(data: Data([0x00, 72]))
        #expect(reading == HeartRateMeasurement(beatsPerMinute: 72))
    }

    @Test func parsesSixteenBitValue() {
        // 0x0104 little-endian = 260
        let reading = HeartRateMeasurement(data: Data([0x01, 0x04, 0x01]))
        #expect(reading?.beatsPerMinute == 260)
    }

    @Test func parsesRRIntervals() {
        // Flags 0x10: 8-bit value plus RR intervals. 1024 units = 1 second,
        // 512 units = half a second.
        let reading = HeartRateMeasurement(data: Data([0x10, 60, 0x00, 0x04, 0x00, 0x02]))
        #expect(reading?.beatsPerMinute == 60)
        #expect(reading?.rrIntervals == [1.0, 0.5])
    }

    @Test func skipsEnergyExpendedBeforeRRIntervals() {
        // Flags 0x18: energy expended (2 bytes) then RR intervals.
        let reading = HeartRateMeasurement(data: Data([0x18, 80, 0xFF, 0xFF, 0x00, 0x04]))
        #expect(reading?.beatsPerMinute == 80)
        #expect(reading?.rrIntervals == [1.0])
    }

    @Test func ignoresTrailingOddByte() {
        let reading = HeartRateMeasurement(data: Data([0x10, 60, 0x00, 0x04, 0x07]))
        #expect(reading?.rrIntervals == [1.0])
    }

    @Test func rejectsEmptyData() {
        #expect(HeartRateMeasurement(data: Data()) == nil)
    }

    @Test func rejectsMissingValue() {
        #expect(HeartRateMeasurement(data: Data([0x00])) == nil)
    }

    @Test func rejectsTruncatedSixteenBitValue() {
        #expect(HeartRateMeasurement(data: Data([0x01, 0x48])) == nil)
    }

    @Test func rejectsTruncatedEnergyExpended() {
        #expect(HeartRateMeasurement(data: Data([0x08, 72, 0x01])) == nil)
    }
}
