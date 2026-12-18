import SwiftUI

/// Latest recovery, sleep stages, steps, resting heart rate and HRV from the
/// WHOOP API. Placeholder until the API client and store exist.
struct TodayView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "Connect WHOOP",
                systemImage: "bed.double",
                description: Text("Sleep, recovery and steps will show here.")
            )
            .navigationTitle("Today")
        }
    }
}
