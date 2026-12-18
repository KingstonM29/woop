import SwiftUI

/// The last 30 days as trends, with a per-day detail view. Placeholder until
/// the store exists.
struct HistoryView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "No history yet",
                systemImage: "chart.xyaxis.line",
                description: Text("Your last 30 days will show here.")
            )
            .navigationTitle("History")
        }
    }
}
