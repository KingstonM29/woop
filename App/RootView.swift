import SwiftUI

/// The three tabs of the app. Each tab's screen lives in its own folder so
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
    }
}
