import Foundation
import Testing
@testable import WoopCore

@Suite struct StrapBatteryTests {
    @Test func readsThePercentageFromTheFirstByte() {
        #expect(StrapBattery(data: Data([72]))?.percent == 72)
        #expect(StrapBattery(data: Data([0]))?.percent == 0)
        #expect(StrapBattery(data: Data([100]))?.percent == 100)
    }

    @Test func ignoresBytesAfterTheFirst() {
        #expect(StrapBattery(data: Data([55, 0xFF]))?.percent == 55)
    }

    @Test func rejectsWhatIsNotAPercentage() {
        #expect(StrapBattery(data: Data()) == nil)
        #expect(StrapBattery(data: Data([101])) == nil)
        #expect(StrapBattery(data: Data([255])) == nil)
    }
}
