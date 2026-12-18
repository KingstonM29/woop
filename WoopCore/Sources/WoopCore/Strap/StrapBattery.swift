import Foundation

/// How charged the strap is, from the standard Bluetooth Battery Level
/// characteristic (0x2A19).
public struct StrapBattery: Equatable, Sendable {
    /// 0 to 100.
    public let percent: Int

    /// A guess, because the strap does not say: `StrapConnection` sets it
    /// when the level has just gone up, which only charging does.
    public var isCharging = false

    /// Parses the raw characteristic value, whose first byte is the
    /// percentage. Returns nil when there is no byte, or it is over 100.
    public init?(data: Data) {
        guard let byte = data.first, byte <= 100 else { return nil }
        percent = Int(byte)
    }
}
