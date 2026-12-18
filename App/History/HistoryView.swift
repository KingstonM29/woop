import Charts
import SwiftUI
import WoopCore

/// The last 30 days as trends, with a list of days underneath.
struct HistoryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("History")
        }
    }

    @ViewBuilder
    private var content: some View {
        if model.days.isEmpty {
            ContentUnavailableView(
                "No history yet",
                systemImage: "chart.xyaxis.line",
                description: Text(emptyMessage)
            )
        } else {
            List {
                Section {
                    TrendChart(
                        title: "Sleep",
                        unit: "hours",
                        style: .bars,
                        tint: .indigo,
                        points: Trend.points(from: model.days) { $0.sleep.map { $0.asleep / 3600 } }
                    )
                    TrendChart(
                        title: "Recovery",
                        unit: "%",
                        style: .bars,
                        tint: .green,
                        points: Trend.points(from: model.days) { $0.recoveryPercent.map(Double.init) }
                    )
                    TrendChart(
                        title: "Steps",
                        unit: "steps",
                        style: .bars,
                        tint: .orange,
                        points: Trend.points(from: model.days) { $0.steps.map(Double.init) }
                    )
                    TrendChart(
                        title: "Resting heart rate",
                        unit: "bpm",
                        style: .line,
                        tint: .red,
                        points: Trend.points(from: model.days) { $0.restingHeartRate.map(Double.init) }
                    )
                } header: {
                    Text("\(model.days.count) days")
                } footer: {
                    if model.showsSampleDays {
                        Text("Sample data, not from your WHOOP.")
                    }
                }

                Section("Days") {
                    ForEach(model.days) { day in
                        NavigationLink(value: day) {
                            DayRow(day: day)
                        }
                    }
                }
            }
            .navigationDestination(for: DaySummary.self) { day in
                DayDetailView(day: day)
            }
            .refreshable { await model.refresh() }
        }
    }
}

extension HistoryView {
    fileprivate var emptyMessage: String {
        switch model.whoopLink {
        case .keyMissing: "Set up WHOOP on the Today tab to see your history."
        case .notConnected: "Connect WHOOP on the Today tab to see your history."
        case .connected, .needsReconnect: "Your days will show here once WHOOP has data."
        }
    }
}

/// One small chart of a single number across the days.
private struct TrendChart: View {
    enum Style { case bars, line }

    let title: String
    let unit: String
    let style: Style
    let tint: Color
    let points: [TrendPoint]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if let average {
                    Text(unit == "%" ? "avg \(average)%" : "avg \(average) \(unit)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }

            if points.isEmpty {
                Text("No data")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 60)
            } else {
                Chart(points) { point in
                    switch style {
                    case .bars:
                        BarMark(
                            x: .value("Day", point.day, unit: .day),
                            y: .value(title, point.value)
                        )
                    case .line:
                        // The run keeps the line from bridging missing days.
                        LineMark(
                            x: .value("Day", point.day, unit: .day),
                            y: .value(title, point.value),
                            series: .value("Run", point.run)
                        )
                        PointMark(
                            x: .value("Day", point.day, unit: .day),
                            y: .value(title, point.value)
                        )
                        .symbolSize(18)
                    }
                }
                .foregroundStyle(tint)
                .chartYScale(domain: .automatic(includesZero: style == .bars))
                .chartYAxis {
                    AxisMarks { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let number = value.as(Double.self) {
                                // A fixed width keeps every chart's plot the
                                // same size, so days line up down the screen.
                                Text(number.formatted(.number.notation(.compactName)))
                                    .frame(width: 32, alignment: .leading)
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    }
                }
                .frame(height: 90)
                .accessibilityLabel("\(title) over \(points.count) days")
            }
        }
        .padding(.vertical, 4)
    }

    private var average: String? {
        guard !points.isEmpty else { return nil }
        let mean = points.map(\.value).reduce(0, +) / Double(points.count)
        return mean < 20
            ? mean.formatted(.number.precision(.fractionLength(1)))
            : Int(mean.rounded()).formatted()
    }
}

/// One day in the list: the date, with recovery and sleep at a glance.
private struct DayRow: View {
    let day: DaySummary

    var body: some View {
        HStack {
            Text(day.localStartDay().formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
            Spacer()
            Text(day.recoveryPercent.map(DisplayFormat.percent) ?? "–")
                .frame(minWidth: 52, alignment: .trailing)
                .foregroundStyle(.secondary)
            Text(day.sleep.map { DisplayFormat.duration($0.asleep) } ?? "–")
                .frame(minWidth: 84, alignment: .trailing)
                .foregroundStyle(.secondary)
        }
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }
}

/// A past day, shown the same way as Today.
struct DayDetailView: View {
    let day: DaySummary

    var body: some View {
        List {
            DaySummarySections(day: day)
        }
        .navigationTitle(day.localStartDay().formatted(.dateTime.weekday(.wide).day().month(.wide)))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

#Preview {
    let model = AppModel.sample()
    HistoryView()
        .environment(model)
        .task { await model.start() }
}
