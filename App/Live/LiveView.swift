import Charts
import SwiftUI
import WoopCore

/// Live heart rate from the strap over Bluetooth.
struct LiveView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Live")
        }
    }

    @ViewBuilder
    private var content: some View {
        switch (model.strapState, model.strapPrompt) {
        case (_, .choose(let straps)):
            StrapChoiceList(straps: straps)

        case (.idle, nil):
            findPrompt(
                title: "Find my strap",
                message: "See your heart rate live from your WHOOP. Broadcast Heart Rate needs to be on in the WHOOP app.",
                button: "Find my strap"
            )

        case (.idle, .notFound):
            findPrompt(
                title: "No strap found",
                message: "In the WHOOP app, open your device settings and switch on Broadcast Heart Rate. Keep the strap on your wrist and close by, then try again.",
                button: "Try again"
            )

        case (.idle, .couldNotConnect):
            findPrompt(
                title: "Couldn't connect",
                message: "Your strap was found, but the connection didn't go through. Keep it on your wrist and close to your phone, then try again.",
                button: "Try again"
            )

        case (.idle, .noHeartRate):
            findPrompt(
                title: "No heart rate from your strap",
                message: "Your strap connected, but it isn't sending heart rate. In the WHOOP app, open your device settings and switch on Broadcast Heart Rate, then try again.",
                button: "Try again"
            )

        case (.bluetoothOff, _):
            ContentUnavailableView(
                "Bluetooth is off",
                systemImage: "antenna.radiowaves.left.and.right.slash",
                description: Text("Turn on Bluetooth in Control Centre or in Settings.")
            )

        case (.permissionDenied, _):
            ContentUnavailableView {
                Label("Bluetooth isn't allowed", systemImage: "hand.raised")
            } description: {
                Text("Allow Bluetooth for Woop in Settings, under Privacy & Security, then Bluetooth.")
            } actions: {
                Button("Open Settings") {
                    if let settings = URL(string: "app-settings:") { openURL(settings) }
                }
                .buttonStyle(.bordered)
            }

        case (.searching, _), (.connecting, _), (.connected, _), (.reconnecting, _):
            liveReadout
        }
    }

    private func findPrompt(title: String, message: String, button: String) -> some View {
        ContentUnavailableView {
            Label(title, systemImage: "heart")
        } description: {
            Text(message)
        } actions: {
            Button(button) {
                model.findStrap()
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var liveReadout: some View {
        ScrollView {
            VStack(spacing: 24) {
                StrapStatusLabel(
                    state: model.strapState,
                    noHeartRate: model.strapPrompt == .noHeartRate,
                    battery: model.strapBattery
                )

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

                if model.strapState == .connected,
                   let zones = model.heartRateZones,
                   let beatsPerMinute = model.heartRate.current
                {
                    ZoneBadge(zone: zones.zone(for: beatsPerMinute))
                        .padding(.top, -12)
                }

                if let today = model.heartRateToday {
                    TodayStats(summary: today)
                }

                VStack(spacing: 8) {
                    HeartRateChart(recent: model.heartRate)
                        .frame(height: 180)

                    Text(model.showsSampleStrap ? "Last 5 minutes. Sample data, not from your WHOOP." : "Last 5 minutes")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if let today = model.heartRateToday, !today.minutesInZone.isEmpty {
                    ZoneTimes(minutesInZone: today.minutesInZone)
                } else if model.heartRateZones == nil {
                    Text("Set your max heart rate in Settings to see your heart rate zones.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                Button("Disconnect", role: .destructive) {
                    model.forgetStrap()
                }
                .buttonStyle(.bordered)
                .padding(.top, 8)
            }
            .padding()
        }
    }
}

extension HeartRateZones {
    /// Cool for easy, hot for hard.
    static func color(of zone: Int) -> Color {
        switch zone {
        case 1: .gray
        case 2: .blue
        case 3: .green
        case 4: .orange
        default: .red
        }
    }
}

/// Which zone the heart rate is in right now.
private struct ZoneBadge: View {
    /// Nil below zone 1.
    let zone: Int?

    var body: some View {
        if let zone {
            Text("Zone \(zone) · \(HeartRateZones.name(of: zone))")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(HeartRateZones.color(of: zone))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(HeartRateZones.color(of: zone).opacity(0.18), in: Capsule())
                .accessibilityLabel("Zone \(zone), \(HeartRateZones.name(of: zone))")
        } else {
            Text("Below zone 1")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.vertical, 5)
        }
    }
}

/// Today's average, lowest and highest heart rate.
private struct TodayStats: View {
    let summary: HeartRateSummary

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 0) {
                stat("Average", summary.average)
                stat("Lowest", summary.lowest)
                stat("Highest", summary.highest)
            }
            .padding(.vertical, 12)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            Text("Today, while your strap was connected")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func stat(_ label: String, _ value: Int) -> some View {
        VStack(spacing: 2) {
            Text(String(value))
                .font(.system(.title2, design: .rounded).weight(.semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(value) beats per minute")
    }
}

/// How long today's heart rate spent in each zone, as bars.
private struct ZoneTimes: View {
    /// Zones 1 to 5, in that order.
    let minutesInZone: [Int]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Time in zones today")
                .font(.subheadline.weight(.semibold))

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                ForEach(Array(minutesInZone.enumerated()), id: \.offset) { index, minutes in
                    let zone = index + 1
                    GridRow {
                        Text("Zone \(zone)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)

                        GeometryReader { geometry in
                            Capsule()
                                .fill(.quaternary)
                                .overlay(alignment: .leading) {
                                    Capsule()
                                        .fill(HeartRateZones.color(of: zone))
                                        .frame(width: geometry.size.width * share(of: minutes))
                                }
                        }
                        .frame(height: 8)

                        Text(DisplayFormat.duration(TimeInterval(minutes * 60)))
                            .font(.footnote)
                            .monospacedDigit()
                            .gridColumnAlignment(.trailing)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        "Zone \(zone), \(HeartRateZones.name(of: zone)), \(DisplayFormat.duration(TimeInterval(minutes * 60)))"
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The longest zone fills the row and the others are measured against it.
    private func share(of minutes: Int) -> CGFloat {
        guard let longest = minutesInZone.max(), longest > 0 else { return 0 }
        return CGFloat(minutes) / CGFloat(longest)
    }
}

/// One line saying what the Bluetooth connection is doing.
private struct StrapStatusLabel: View {
    let state: StrapState
    /// The strap is linked but has no heart rate to offer.
    let noHeartRate: Bool
    let battery: StrapBattery?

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
                .multilineTextAlignment(.center)
            if let battery {
                StrapBatteryLabel(battery: battery)
                    .padding(.leading, 8)
            }
        }
    }

    private var text: String {
        switch state {
        case .searching: "Searching for your strap"
        case .connecting: "Connecting"
        case .connected: "Connected"
        case .reconnecting where noHeartRate:
            "Your strap isn't sending heart rate. Switch on Broadcast Heart Rate in the WHOOP app."
        case .reconnecting: "Strap out of range. Waiting for it to come back"
        case .idle, .bluetoothOff, .permissionDenied: ""
        }
    }
}

/// Shown when more than one strap is nearby, so the owner picks theirs.
private struct StrapChoiceList: View {
    @Environment(AppModel.self) private var model
    let straps: [Strap]

    var body: some View {
        List {
            Section {
                ForEach(straps) { strap in
                    Button(strap.name) {
                        model.chooseStrap(strap)
                    }
                }
            } header: {
                Text("Which strap is yours?")
            } footer: {
                Text("More than one strap is nearby. Yours has the same name in the WHOOP app, under your device settings.")
            }

            Section {
                Button("Cancel", role: .cancel) {
                    model.forgetStrap()
                }
            }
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
