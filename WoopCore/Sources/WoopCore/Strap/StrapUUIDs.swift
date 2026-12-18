import Foundation

/// Bluetooth identifiers the app uses. Kept as plain strings so this file has
/// no CoreBluetooth dependency; wrap them in `CBUUID(string:)` where needed.
public enum StrapUUIDs {
    /// Standard Bluetooth Heart Rate service. A WHOOP only advertises it when
    /// "Broadcast Heart Rate" is on in the WHOOP app.
    public static let heartRateService = "180D"

    /// Standard Heart Rate Measurement characteristic (notify).
    public static let heartRateMeasurement = "2A37"
}
