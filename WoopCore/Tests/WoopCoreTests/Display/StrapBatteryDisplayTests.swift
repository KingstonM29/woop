import Foundation
import Testing
@testable import WoopCore

@Suite struct StrapBatteryDisplayTests {
    func battery(_ percent: UInt8) -> StrapBattery {
        StrapBattery(data: Data([percent]))!
    }

    @Test func textIsThePercentage() {
        #expect(battery(72).text == "72%")
    }

    @Test func isLowAtTwentyPercentAndBelow() {
        #expect(!battery(21).isLow)
        #expect(battery(20).isLow)
        #expect(battery(0).isLow)
    }

    @Test(arguments: [
        (UInt8(100), "battery.100percent"),
        (88, "battery.100percent"),
        (87, "battery.75percent"),
        (63, "battery.75percent"),
        (62, "battery.50percent"),
        (38, "battery.50percent"),
        (37, "battery.25percent"),
        (13, "battery.25percent"),
        (12, "battery.0percent"),
        (0, "battery.0percent"),
    ])
    func symbolIsTheNearestQuarter(percent: UInt8, symbol: String) {
        #expect(battery(percent).symbolName == symbol)
    }

    @Test func longTextSaysWhenCharging() {
        var charging = battery(72)
        charging.isCharging = true
        #expect(battery(72).longText == "72%")
        #expect(charging.longText == "72%, charging")
    }

    @Test func aChargingStrapIsNotShownAsLow() {
        var charging = battery(10)
        charging.isCharging = true
        #expect(battery(10).needsCharging)
        #expect(!charging.needsCharging)
    }
}
