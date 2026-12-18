import SwiftUI
import WoopCore

/// The strap's charge as a battery icon and a percentage: green with a
/// lightning bolt while it charges, red when it is low and not charging.
struct StrapBatteryLabel: View {
    let battery: StrapBattery

    private var tint: Color {
        if battery.isCharging { .green } else if battery.needsCharging { .red } else { .secondary }
    }

    var body: some View {
        // Not a `Label`: a toolbar shows only a label's icon, and the number
        // is the point.
        HStack(spacing: 5) {
            if battery.isCharging {
                Image(systemName: "bolt.fill")
                    .imageScale(.small)
            }
            Image(systemName: battery.symbolName)
            Text(battery.text)
                .monospacedDigit()
        }
        .font(.subheadline)
        .fontWeight(battery.isCharging ? .semibold : .regular)
        .foregroundStyle(tint)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            battery.isCharging
                ? "Strap battery \(battery.percent) percent, charging"
                : "Strap battery \(battery.percent) percent"
        )
    }
}
