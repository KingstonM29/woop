import SwiftUI
import WoopCore

/// The strap's charge as a battery icon and a percentage, red when low.
struct StrapBatteryLabel: View {
    let battery: StrapBattery

    var body: some View {
        // Not a `Label`: a toolbar shows only a label's icon, and the number
        // is the point.
        HStack(spacing: 5) {
            Image(systemName: battery.symbolName)
            Text(battery.text)
                .monospacedDigit()
        }
        .font(.subheadline)
        .foregroundStyle(battery.isLow ? Color.red : Color.secondary)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Strap battery \(battery.percent) percent")
    }
}
