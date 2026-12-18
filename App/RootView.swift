import SwiftUI

/// The three tabs of the app, always in the dark look. Each tab's screen lives in its own folder so
/// separate pieces of work touch separate files.
struct RootView: View {
    var body: some View {
        TabView {
            TodayView()
                .tabItem { Label("Today", systemImage: "sun.max") }
            LiveView()
                .tabItem { Label("Live", systemImage: "heart") }
            HistoryView()
                .tabItem { Label("History", systemImage: "chart.xyaxis.line") }
        }
        // One look everywhere: black like the strap, with the numbers in
        // colour. The app does not follow the phone's light setting.
        .preferredColorScheme(.dark)
    }
}
