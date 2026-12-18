import Foundation

extension StrapBattery {
    /// "72%"
    public var text: String { DisplayFormat.percent(percent) }

    /// "72%, charging" where there is room to say so in words.
    public var longText: String { isCharging ? "\(text), charging" : text }

    public var isLow: Bool { percent <= 20 }

    /// Low and not already on its charger: worth showing in red.
    public var needsCharging: Bool { isLow && !isCharging }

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
