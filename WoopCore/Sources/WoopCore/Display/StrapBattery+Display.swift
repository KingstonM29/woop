import Foundation

extension StrapBattery {
    /// "72%"
    public var text: String { DisplayFormat.percent(percent) }

    /// Time to charge.
    public var isLow: Bool { percent <= 20 }

    /// The SF Symbol whose fill is nearest the level.
    public var symbolName: String {
        switch percent {
        case 88...: "battery.100percent"
        case 63...: "battery.75percent"
        case 38...: "battery.50percent"
        case 13...: "battery.25percent"
        default: "battery.0percent"
        }
    }
}
