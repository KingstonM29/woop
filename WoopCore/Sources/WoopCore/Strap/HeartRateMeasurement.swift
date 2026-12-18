import Foundation

/// One reading from the standard Bluetooth Heart Rate Measurement
/// characteristic (0x2A37), which a WHOOP sends when "Broadcast Heart Rate"
/// is switched on in the WHOOP app.
public struct HeartRateMeasurement: Equatable, Sendable {
    /// Heart rate in beats per minute.
    public let beatsPerMinute: Int

    /// Time between beats in seconds, oldest first. Empty when the strap did
    /// not include any in this reading.
    public let rrIntervals: [Double]

    public init(beatsPerMinute: Int, rrIntervals: [Double] = []) {
        self.beatsPerMinute = beatsPerMinute
        self.rrIntervals = rrIntervals
    }

    /// Parses the raw characteristic value. Returns nil when the bytes are too
    /// short to hold what the flags byte says they hold.
    public init?(data: Data) {
        let bytes = [UInt8](data)
        guard let flags = bytes.first else { return nil }

        let valueIs16Bit = flags & 0x01 != 0
        let hasEnergyExpended = flags & 0x08 != 0
        let hasRRIntervals = flags & 0x10 != 0

        var index = 1

        if valueIs16Bit {
            guard let value = Self.readUInt16(bytes, at: index) else { return nil }
            beatsPerMinute = Int(value)
            index += 2
        } else {
            guard index < bytes.count else { return nil }
            beatsPerMinute = Int(bytes[index])
            index += 1
        }

        if hasEnergyExpended {
            guard Self.readUInt16(bytes, at: index) != nil else { return nil }
            index += 2
        }

        var intervals: [Double] = []
        if hasRRIntervals {
            // Each interval is a 16-bit count of 1/1024 second units.
            while let raw = Self.readUInt16(bytes, at: index) {
                intervals.append(Double(raw) / 1024.0)
                index += 2
            }
        }
        rrIntervals = intervals
    }

    private static func readUInt16(_ bytes: [UInt8], at index: Int) -> UInt16? {
        guard index >= 0, index + 1 < bytes.count else { return nil }
        return UInt16(bytes[index]) | (UInt16(bytes[index + 1]) << 8)
    }
}
