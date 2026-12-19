import Foundation

/// Five heart rate zones worked out from the owner's resting and maximum
/// heart rate. The gap between the two is the heart rate reserve; zone 1
/// starts halfway up it and each later zone a tenth of it higher.
public struct HeartRateZones: Equatable, Sendable {
    public let resting: Int
    public let maximum: Int

    /// Nil when the numbers cannot be a person's, or leave too little
    /// between them to split into zones.
    public init?(resting: Int, maximum: Int) {
        guard (30...120).contains(resting), (100...230).contains(maximum), maximum - resting >= 30 else {
            return nil
        }
        self.resting = resting
        self.maximum = maximum
    }

    /// The lowest heart rate in a zone, 1 to 5.
    public func lowerBound(of zone: Int) -> Int {
        let share = 0.4 + 0.1 * Double(zone)
        return resting + Int((Double(maximum - resting) * share).rounded())
    }

    /// 1 to 5, or nil for a heart rate below zone 1.
    public func zone(for beatsPerMinute: Int) -> Int? {
        (1...5).last { beatsPerMinute >= lowerBound(of: $0) }
    }

    public static func name(of zone: Int) -> String {
        switch zone {
        case 1: "Easy"
        case 2: "Light"
        case 3: "Moderate"
        case 4: "Hard"
        default: "Max"
        }
    }
}

/// Heart rate over a stretch of time, from the minutes the app recorded
/// while the strap was connected.
public struct HeartRateSummary: Equatable, Sendable {
    public let average: Int
    public let lowest: Int
    public let highest: Int
    /// Minutes spent in zones 1 to 5, in that order. Empty without zones.
    public let minutesInZone: [Int]

    /// Nil when nothing was recorded.
    public init?(minutes: [HeartRateMinute], zones: HeartRateZones?) {
        let readings = minutes.reduce(0) { $0 + $1.sampleCount }
        guard let lowest = minutes.map(\.minimum).min(),
              let highest = minutes.map(\.maximum).max(),
              readings > 0
        else { return nil }

        // A minute cut short by a drop-out holds fewer readings, so it
        // counts for less.
        let total = minutes.reduce(0.0) { $0 + $1.average * Double($1.sampleCount) }
        average = Int((total / Double(readings)).rounded())
        self.lowest = lowest
        self.highest = highest

        if let zones {
            var counts = [Int](repeating: 0, count: 5)
            for minute in minutes {
                if let zone = zones.zone(for: Int(minute.average.rounded())) { counts[zone - 1] += 1 }
            }
            minutesInZone = counts
        } else {
            minutesInZone = []
        }
    }
}
