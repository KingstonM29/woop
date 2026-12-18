import Charts
import SwiftUI
import WoopCore

/// Live heart rate from the strap over Bluetooth.
struct LiveView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Live")
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.strapState {
        case .idle:
            ContentUnavailableView {
                Label(model.strapSearchTimedOut ? "No strap found" : "Find my strap", systemImage: "heart")
            } description: {
                if model.strapSearchTimedOut {
                    Text("In the WHOOP app, open your device settings and switch on Broadcast Heart Rate. Keep the strap on your wrist and close by, then try again.")
                } else {
                    Text("See your heart rate live from your WHOOP. Broadcast Heart Rate needs to be on in the WHOOP app.")
                }
            } actions: {
                Button(model.strapSearchTimedOut ? "Try again" : "Find my strap") {
                    model.findStrap()
                }
                .buttonStyle(.borderedProminent)
            }

        case .bluetoothOff:
            ContentUnavailableView(
                "Bluetooth is off",
                systemImage: "antenna.radiowaves.left.and.right.slash",
                description: Text("Turn on Bluetooth in Control Centre or in Settings.")
            )

        case .permissionDenied:
            ContentUnavailableView(
                "Bluetooth isn't allowed",
                systemImage: "hand.raised",
                description: Text("Allow Bluetooth for Woop in Settings, under Privacy & Security, then Bluetooth.")
            )

        case .searching, .connecting, .connected, .reconnecting:
            liveReadout
        }
    }

    private var liveReadout: some View {
        VStack(spacing: 24) {
            StrapStatusLabel(state: model.strapState)

            VStack(spacing: 0) {
                Text(model.heartRate.current.map(String.init) ?? "–")
                    .font(.system(size: 96, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(model.strapState == .connected ? .primary : .secondary)
                Text("bpm")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(model.heartRate.current.map { "\($0) beats per minute" } ?? "No reading yet")

            HeartRateChart(recent: model.heartRate)
                .frame(height: 180)

            Text(model.showsSampleStrap ? "Last 5 minutes. Sample data, not from your WHOOP." : "Last 5 minutes")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Spacer()

            Button("Disconnect", role: .destructive) {
                model.forgetStrap()
            }
            .buttonStyle(.bordered)
        }
        .padding()
    }
}

/// One line saying what the Bluetooth connection is doing.
private struct StrapStatusLabel: View {
    let state: StrapState

    var body: some View {
        HStack(spacing: 8) {
            if state == .connected {
                Image(systemName: "circle.fill")
                    .font(.caption2)
                    .foregroundStyle(.green)
                    .accessibilityHidden(true)
            } else {
                ProgressView()
                    .controlSize(.small)
            }
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var text: String {
        switch state {
        case .searching: "Searching for your strap"
        case .connecting: "Connecting"
        case .connected: "Connected"
        case .reconnecting: "Strap out of range. Waiting for it to come back"
        case .idle, .bluetoothOff, .permissionDenied: ""
        }
    }
}

/// The last few minutes of heart rate as a line.
private struct HeartRateChart: View {
    let recent: RecentHeartRate

    var body: some View {
        if let timeRange = recent.timeRange, let valueRange = recent.chartRange {
            Chart(recent.samples, id: \.time) { sample in
                LineMark(
                    x: .value("Time", sample.time),
                    y: .value("Heart rate", sample.beatsPerMinute)
                )
                .interpolationMethod(.monotone)
                .foregroundStyle(.red)
            }
            .chartXScale(domain: timeRange)
            .chartYScale(domain: valueRange)
            .chartXAxis {
                AxisMarks(values: .stride(by: .minute)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.hour().minute())
                }
            }
            .accessibilityLabel("Heart rate over the last 5 minutes")
        } else {
            RoundedRectangle(cornerRadius: 12)
                .fill(.quaternary)
                .overlay {
                    Text("Waiting for the first reading")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
        }
    }
}

#Preview {
    LiveView()
        .environment(AppModel.sample())
}
