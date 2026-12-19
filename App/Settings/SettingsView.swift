import SwiftUI
import WoopCore

/// WHOOP sign-in, the remembered strap, and clearing saved data.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingDelete = false
    @State private var maxHeartRateText = ""
    @State private var restingHeartRateText = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Status", value: whoopStatus)
                    switch model.whoopLink {
                    case .keyMissing:
                        Button("Try with sample data") {
                            Task { await model.useSampleData() }
                        }
                    case .notConnected:
                        ConnectWhoopButton()
                    case .needsReconnect:
                        ConnectWhoopButton("Reconnect WHOOP")
                        Button("Disconnect WHOOP", role: .destructive) {
                            Task { await model.disconnectWhoop() }
                        }
                    case .connected:
                        Button("Disconnect WHOOP", role: .destructive) {
                            Task { await model.disconnectWhoop() }
                        }
                    }
                } header: {
                    Text("WHOOP account")
                } footer: {
                    if let problem = model.signInProblem {
                        Text(problem)
                    } else if model.whoopLink == .keyMissing {
                        Text("Add your WHOOP developer key to Config/Secrets.xcconfig and install the app again.")
                    }
                }

                Section("Strap") {
                    LabeledContent("Status", value: strapStatus)
                    if let battery = model.strapBattery {
                        LabeledContent("Battery", value: battery.text)
                    }
                    if let remembered = model.strap.rememberedStrap {
                        LabeledContent("Remembered", value: remembered.name)
                    }
                    if model.strapState != .idle || model.strap.rememberedStrap != nil {
                        Button("Forget strap", role: .destructive) {
                            model.forgetStrap()
                        }
                    }
                }

                Section {
                    LabeledContent("Max heart rate") {
                        numberField("Not set", text: $maxHeartRateText)
                    }
                    if let fromWhoop = model.whoopRestingHeartRate {
                        LabeledContent("Resting heart rate", value: "\(fromWhoop), from WHOOP")
                    } else {
                        LabeledContent("Resting heart rate") {
                            numberField(String(AppModel.usualRestingHeartRate), text: $restingHeartRateText)
                        }
                    }
                } header: {
                    Text("Heart rate zones")
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        if model.maxHeartRate != nil, model.heartRateZones == nil {
                            Text("Those two numbers don't work together. Max is usually between 150 and 210, and well above resting.")
                                .foregroundStyle(.red)
                        }
                        Text("Live shows your zone once max heart rate is set. If you don't know yours, 220 minus your age is the usual estimate. The five zones split the range between resting and max.")
                    }
                }
                .onAppear {
                    maxHeartRateText = model.maxHeartRate.map(String.init) ?? ""
                    restingHeartRateText = model.restingHeartRateSetting.map(String.init) ?? ""
                }
                .onChange(of: maxHeartRateText) { _, text in
                    model.maxHeartRate = Int(text.filter(\.isNumber))
                }
                .onChange(of: restingHeartRateText) { _, text in
                    model.restingHeartRateSetting = Int(text.filter(\.isNumber))
                }

                Section {
                    Button("Delete all saved data", role: .destructive) {
                        confirmingDelete = true
                    }
                } footer: {
                    Text("Removes the days and heart rate readings saved on this phone. Your WHOOP account and the WHOOP app are not affected.")
                }
            }
            .navigationTitle("Settings")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog(
                "Delete all saved data?",
                isPresented: $confirmingDelete,
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    Task { await model.deleteAllData() }
                }
            } message: {
                Text("This can't be undone. Your data stays in the WHOOP app.")
            }
        }
    }

    /// A right-aligned box for a heart rate. Text-backed so each digit is
    /// kept as it is typed: the number pad has no Return key to commit with.
    private func numberField(_ prompt: String, text: Binding<String>) -> some View {
        TextField(prompt, text: text)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            #if os(iOS)
            .keyboardType(.numberPad)
            #endif
            .accessibilityHint("Beats per minute")
    }

    private var whoopStatus: String {
        switch model.whoopLink {
        case .keyMissing: "WHOOP key missing"
        case .notConnected: model.showsSampleDays ? "Not connected (sample mode)" : "Not connected"
        case .connected: model.showsSampleDays ? "Connected (sample data)" : "Connected"
        case .needsReconnect: "Sign-in expired"
        }
    }

    private var strapStatus: String {
        switch model.strapState {
        case .idle: "No strap"
        case .bluetoothOff: "Bluetooth is off"
        case .permissionDenied: "Bluetooth not allowed"
        case .searching: "Searching"
        case .connecting: "Connecting"
        case .connected: model.showsSampleStrap ? "Connected (sample strap)" : "Connected"
        case .reconnecting: "Out of range"
        }
    }
}

#Preview {
    SettingsView()
        .environment(AppModel.sample())
}
