import SwiftUI
import WoopCore

/// The most recent WHOOP day under the app's name: recovery, resting heart
/// rate and HRV, sleep stages and steps.
struct TodayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingSettings = false

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Today")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    // Takes the title's place. The tab bar already says
                    // "Today", and VoiceOver still reads the title above.
                    ToolbarItem(placement: .principal) {
                        WoopWordmark()
                    }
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
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await model.refresh() }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.whoopLink {
        case .keyMissing:
            ContentUnavailableView {
                Label("WHOOP key missing", systemImage: "key")
            } description: {
                Text("This copy of the app was built without a WHOOP developer key. Add yours to Config/Secrets.xcconfig and install the app again. The README has the steps.")
            } actions: {
                Button("Try with sample data") {
                    Task { await model.useSampleData() }
                }
                .buttonStyle(.bordered)
            }

        case .notConnected:
            ContentUnavailableView {
                Label("Connect WHOOP", systemImage: "bed.double")
            } description: {
                if let problem = model.signInProblem {
                    Text(problem)
                } else if model.showsSampleDays {
                    Text("Sample mode. Connecting shows made-up numbers, not your WHOOP.")
                } else {
                    Text("Sign in to your WHOOP account to see your sleep, recovery and steps.")
                }
            } actions: {
                if model.isSigningIn {
                    ProgressView()
                } else {
                    ConnectWhoopButton()
                        .buttonStyle(.borderedProminent)
                }
            }

        case .connected, .needsReconnect:
            if let day = model.today {
                dayList(day)
            } else if model.isRefreshing {
                ProgressView("Loading from WHOOP")
            } else {
                nothingYet
            }
        }
    }

    private var nothingYet: some View {
        ContentUnavailableView {
            Label("Nothing from WHOOP yet", systemImage: "clock")
        } description: {
            if model.whoopLink == .needsReconnect {
                Text("WHOOP needs you to sign in again.")
            } else {
                Text(model.refreshProblem ?? "Open the WHOOP app so it can sync, then try again.")
            }
        } actions: {
            if model.whoopLink == .needsReconnect {
                ConnectWhoopButton("Reconnect WHOOP")
                    .buttonStyle(.borderedProminent)
            } else {
                Button("Try again") {
                    Task { await model.refresh() }
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func dayList(_ day: DaySummary) -> some View {
        List {
            if model.whoopLink == .needsReconnect {
                Section {
                    ConnectWhoopButton("Reconnect WHOOP")
                } footer: {
                    Text(model.signInProblem ?? "WHOOP needs you to sign in again. These are your last saved numbers.")
                }
            }

            TodayDashboard(day: day, days: model.days)

            Section {
                EmptyView()
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("The small charts show the last 7 days.")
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
