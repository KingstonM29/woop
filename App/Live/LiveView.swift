import SwiftUI

/// Live heart rate from the strap over Bluetooth. Placeholder until the strap
/// connection exists.
struct LiveView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "Find my strap",
                systemImage: "heart",
                description: Text("Live heart rate from your WHOOP will show here.")
            )
            .navigationTitle("Live")
        }
    }
}
