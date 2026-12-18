import Foundation

/// Bluetooth identifiers the app uses. Kept as plain strings so this file has
/// no CoreBluetooth dependency; wrap them in `CBUUID(string:)` where needed.
public enum StrapUUIDs {
    /// Standard Bluetooth Heart Rate service. A WHOOP only advertises it when
    /// "Broadcast Heart Rate" is on in the WHOOP app.
    public static let heartRateService = "180D"

    /// Standard Heart Rate Measurement characteristic (notify).
    public static let heartRateMeasurement = "2A37"

    /// Standard Bluetooth Battery service.
    public static let batteryService = "180F"

    /// Standard Battery Level characteristic (read, and notify on some
    /// devices): one byte, 0 to 100.
    public static let batteryLevel = "2A19"
}
