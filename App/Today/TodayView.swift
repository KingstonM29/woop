import SwiftUI
import WoopCore

/// The most recent WHOOP day: recovery, sleep stages, steps, resting heart
/// rate and HRV.
struct TodayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingSettings = false

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Today")
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            showingSettings = true
                        } label: {
                            Label("Settings", systemImage: "gearshape")
                        }
                    }
                }
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
        .task { await model.refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await model.refresh() }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.whoopLink {
        case .notConnected:
            ContentUnavailableView {
                Label("Connect WHOOP", systemImage: "bed.double")
            } description: {
                Text("Sign in to your WHOOP account to see your sleep, recovery and steps.")
            } actions: {
                Button("Connect WHOOP") {
                    Task { await model.connectWhoop() }
                }
                .buttonStyle(.borderedProminent)
            }

        case .connected, .needsReconnect:
            if let day = model.today {
                dayList(day)
            } else if model.isRefreshing {
                ProgressView("Loading from WHOOP")
            } else {
                ContentUnavailableView(
                    "Nothing from WHOOP yet",
                    systemImage: "clock",
                    description: Text(model.refreshProblem ?? "Open the WHOOP app so it can sync, then pull down to refresh.")
                )
            }
        }
    }

    private func dayList(_ day: DaySummary) -> some View {
        List {
            if model.whoopLink == .needsReconnect {
                Section {
                    Button("Reconnect WHOOP") {
                        Task { await model.connectWhoop() }
                    }
                } footer: {
                    Text("WHOOP needs you to sign in again. These are your last saved numbers.")
                }
            }

            DaySummarySections(day: day)

            Section {
                EmptyView()
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    if let problem = model.refreshProblem {
                        Text(problem)
                    }
                    if let updated = model.lastUpdated {
                        Text("Updated \(updated.formatted(date: .omitted, time: .shortened))")
                    }
                    if model.showsSampleDays {
                        Text("Sample data, not from your WHOOP.")
                    }
                }
            }
        }
        .refreshable { await model.refresh() }
    }
}

#Preview {
    TodayView()
        .environment(AppModel.sample())
}
