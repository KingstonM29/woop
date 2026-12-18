import Charts
import SwiftUI
import WoopCore

/// The newest day as pictures, each number in its own colour: recovery as a
/// strap that fills up, sleep as a band split by stage, and every other
/// number beside its last seven days. Goes inside a `List`.
struct TodayDashboard: View {
    let day: DaySummary
    /// Saved days, newest first, for the small seven-day charts.
    let days: [DaySummary]

    var body: some View {
        Section {
            RecoveryCard(day: day)
        } header: {
            Text(day.localDay().formatted(.dateTime.weekday(.wide).month(.wide).day()))
        }

        Section("Sleep") {
            if let sleep = day.sleep {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 16) {
                        BigNumber(
                            symbol: "moon.fill", tint: .indigo,
                            label: "Asleep", value: DisplayFormat.duration(sleep.asleep)
                        )
                        Spacer(minLength: 0)
                        WeekChart(title: "Sleep", style: .bars, tint: .indigo, days: days, today: day) {
                            $0.sleep.map { $0.asleep / 3600 }
                        }
                    }
                    SleepBand(stages: sleep)
                }
                .padding(.vertical, 6)

                ForEach(SleepStage.allCases) { stage in
                    LabeledContent {
                        Text(DisplayFormat.duration(stage.seconds(in: sleep)))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                    } label: {
                        HStack(spacing: 10) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(stage.color)
                                .frame(width: 12, height: 12)
                                .accessibilityHidden(true)
                            Text(stage.name)
                        }
                        // Lines between rows start at the swatch, not after it.
                        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                    }
                }
            } else {
                MetricRow("Asleep", nil, placeholder: DisplayFormat.placeholder(for: day.sleepState))
            }
        }

        Section {
            HStack(spacing: 16) {
                BigNumber(
                    symbol: "figure.walk", tint: .orange,
                    label: "Steps", value: day.steps.map { DisplayFormat.steps($0) }
                )
                Spacer(minLength: 0)
                WeekChart(title: "Steps", style: .bars, tint: .orange, days: days, today: day) {
                    $0.steps.map(Double.init)
                }
            }
            .padding(.vertical, 6)
        } footer: {
            Text(DaySummarySections.stepsNote)
        }

        Section("Heart") {
            HStack(spacing: 16) {
                BigNumber(
                    symbol: "heart.fill", tint: .pink,
                    label: "Resting heart rate", value: day.restingHeartRate.map(String.init), unit: "bpm"
                )
                Spacer(minLength: 0)
                WeekChart(title: "Resting heart rate", style: .line, tint: .pink, days: days, today: day) {
                    $0.restingHeartRate.map(Double.init)
                }
            }
            .padding(.vertical, 6)

            HStack(spacing: 16) {
                BigNumber(
                    symbol: "waveform.path.ecg", tint: .mint,
                    label: "HRV", value: day.hrvMilliseconds.map(DisplayFormat.hrv), unit: "ms"
                )
                Spacer(minLength: 0)
                WeekChart(title: "HRV", style: .line, tint: .mint, days: days, today: day) {
                    $0.hrvMilliseconds
                }
            }
            .padding(.vertical, 6)
        }
    }
}

/// A label with its own coloured symbol, over a large number.
private struct BigNumber: View {
    let symbol: String
    let tint: Color
    let label: String
    /// Nil shows a dash: WHOOP has no number.
    let value: String?
    var unit: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)
                Text(label)
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value ?? "–")
                    .font(.system(.title, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(value == nil ? .secondary : .primary)
                if let unit, value != nil {
                    Text(unit)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Recovery

/// Recovery as the strap from the wordmark, with the number inside it.
private struct RecoveryCard: View {
    let day: DaySummary
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize: CGFloat = 60

    var body: some View {
        RecoveryStrap(percent: day.recoveryPercent)
            .frame(width: 224, height: 224)
            .overlay { centre }
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(recoveryLabel)
    }

    @ViewBuilder
    private var centre: some View {
        if let percent = day.recoveryPercent {
            VStack(spacing: -2) {
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text("\(percent)")
                        .font(.system(size: numberSize, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("%")
                        .font(.system(size: numberSize * 0.42, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                Text("Recovery")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } else {
            VStack(spacing: 4) {
                Text("Recovery")
                    .font(.headline)
                Text(DisplayFormat.placeholder(for: day.recoveryState))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: 128)
        }
    }

    private var recoveryLabel: String {
        if let percent = day.recoveryPercent {
            "Recovery, \(DisplayFormat.percent(percent))"
        } else {
            "Recovery, \(DisplayFormat.placeholder(for: day.recoveryState))"
        }
    }
}

/// The strap from the wordmark, large: the band fills clockwise from the
/// clasp as recovery rises, in WHOOP's green, yellow or red.
private struct RecoveryStrap: View {
    let percent: Int?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How much of the band is filled right now, 0 to 1.
    @State private var shown: Double = 0

    /// Where the fill starts, tucked under the right edge of the clasp.
    private static let fillStart: Double = -79
    /// A full band ends tucked under the clasp's left edge.
    private static let fullSweep: Double = 338

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let band = side * 0.115
            let clasp = band * 1.22
            let corner = band * 0.14
            // Keeps the clasp, the widest part, inside the frame.
            let inset = clasp / 2
            let seam = band / 2 - band * 0.2

            ZStack {
                Circle()
                    .inset(by: inset)
                    .stroke(.white.opacity(0.09), lineWidth: band)
                stitches(start: 0, sweep: 360, inset: inset, seam: seam, color: .white.opacity(0.16))

                if shown > 0 {
                    StrapArc(startDegrees: Self.fillStart, sweepDegrees: shown * Self.fullSweep)
                        .inset(by: inset)
                        .stroke(zoneColor, style: StrokeStyle(lineWidth: band, lineCap: .round))
                        // The colour lights the panel a little, like a status light.
                        .shadow(color: zoneColor.opacity(0.5), radius: 9)
                    stitches(
                        start: Self.fillStart,
                        sweep: shown * Self.fullSweep,
                        inset: inset,
                        seam: seam,
                        color: .black.opacity(0.24)
                    )
                }

                StrapClasp(
                    spanDegrees: 30,
                    thickness: clasp - corner * 2,
                    centreInset: inset,
                    corner: corner,
                    shine: 0.2
                )
                .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear { fill() }
        .onChange(of: percent) { fill() }
    }

    /// The two dashed lines that make the band read as stitched fabric.
    private func stitches(start: Double, sweep: Double, inset: CGFloat, seam: CGFloat, color: Color) -> some View {
        let style = StrokeStyle(lineWidth: 1, lineCap: .round, dash: [3, 4])
        return ZStack {
            StrapArc(startDegrees: start, sweepDegrees: sweep)
                .inset(by: inset - seam)
                .stroke(color, style: style)
            StrapArc(startDegrees: start, sweepDegrees: sweep)
                .inset(by: inset + seam)
                .stroke(color, style: style)
        }
    }

    private func fill() {
        let target = Double(min(max(percent ?? 0, 0), 100)) / 100
        if reduceMotion {
            shown = target
        } else {
            withAnimation(.easeOut(duration: 0.9)) { shown = target }
        }
    }

    /// WHOOP's own zones: 67 and up is green, 34 to 66 yellow, below red.
    private var zoneColor: Color {
        switch percent ?? 0 {
        case 67...: Color(red: 0.19, green: 0.82, blue: 0.35)
        case 34...66: Color(red: 1.0, green: 0.80, blue: 0.04)
        default: Color(red: 1.0, green: 0.27, blue: 0.23)
        }
    }
}

// MARK: Sleep

/// The parts of a night, deepest first.
private enum SleepStage: CaseIterable, Identifiable {
    case deep, rem, light, awake

    var id: Self { self }

    var name: String {
        switch self {
        case .deep: "Deep"
        case .rem: "REM"
        case .light: "Light"
        case .awake: "Awake"
        }
    }

    var color: Color {
        switch self {
        case .deep: .indigo
        case .rem: .purple
        case .light: .cyan
        case .awake: .gray
        }
    }

    func seconds(in stages: SleepStages) -> TimeInterval {
        switch self {
        case .deep: stages.deep
        case .rem: stages.rem
        case .light: stages.light
        case .awake: stages.awake
        }
    }
}

/// One band divided by how long each stage lasted. WHOOP gives totals, not
/// the order they happened in, so this is a share of the night, not a
/// timeline.
private struct SleepBand: View {
    let stages: SleepStages

    var body: some View {
        GeometryReader { proxy in
            let parts = SleepStage.allCases.filter { $0.seconds(in: stages) > 0 }
            let total = parts.reduce(0) { $0 + $1.seconds(in: stages) }
            let gap: CGFloat = 2
            let room = max(proxy.size.width - gap * CGFloat(max(parts.count - 1, 0)), 0)

            HStack(spacing: gap) {
                ForEach(parts) { stage in
                    Rectangle()
                        .fill(stage.color)
                        .frame(width: total > 0 ? room * stage.seconds(in: stages) / total : 0)
                }
            }
        }
        .frame(height: 16)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}

// MARK: The last seven days

/// One number over the last seven days, with the newest day picked out. Small
/// enough to sit beside the number itself, so it has no axes.
private struct WeekChart: View {
    enum Style { case bars, line }

    let title: String
    let style: Style
    let tint: Color
    let days: [DaySummary]
    let today: DaySummary
    let value: (DaySummary) -> Double?

    var body: some View {
        let calendar = Calendar.current
        let end = calendar.startOfDay(for: today.localDay(calendar: calendar))
        let start = calendar.date(byAdding: .day, value: -6, to: end) ?? end
        let after = calendar.date(byAdding: .day, value: 1, to: end) ?? end
        let points = Trend.points(from: days, calendar: calendar, value: value)
            .filter { $0.day >= start && $0.day <= end }

        if points.count > 1 {
            chart(points, newest: end)
                .chartXScale(domain: start...after)
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .frame(width: 116, height: 46)
                .accessibilityLabel("\(title) over the last 7 days")
        }
    }

    @ViewBuilder
    private func chart(_ points: [TrendPoint], newest: Date) -> some View {
        switch style {
        case .bars:
            Chart(points) { point in
                BarMark(
                    x: .value("Day", point.day, unit: .day),
                    y: .value(title, point.value)
                )
                .cornerRadius(2.5)
                .foregroundStyle(tint.opacity(point.day == newest ? 1 : 0.4))
            }

        case .line:
            // A line that starts at zero would be flat, so the chart covers
            // only the range the week moved in, with a little room.
            let values = points.map(\.value)
            let low = values.min() ?? 0
            let high = values.max() ?? 1
            let room = max((high - low) * 0.25, 1)

            Chart(points) { point in
                AreaMark(
                    x: .value("Day", point.day, unit: .day),
                    yStart: .value("Floor", low - room),
                    yEnd: .value(title, point.value)
                )
                .interpolationMethod(.monotone)
                .foregroundStyle(
                    LinearGradient(colors: [tint.opacity(0.38), tint.opacity(0)], startPoint: .top, endPoint: .bottom)
                )
                LineMark(
                    x: .value("Day", point.day, unit: .day),
                    y: .value(title, point.value)
                )
                .interpolationMethod(.monotone)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .foregroundStyle(tint)
                if point.day == newest {
                    PointMark(
                        x: .value("Day", point.day, unit: .day),
                        y: .value(title, point.value)
                    )
                    .symbolSize(46)
                    .foregroundStyle(tint)
                }
            }
            .chartYScale(domain: (low - room)...(high + room))
        }
    }
}

#Preview("Scored day") {
    List {
        TodayDashboard(day: SampleData.days(count: 1, endingAt: .now)[0], days: SampleData.days(count: 30, endingAt: .now))
    }
    .preferredColorScheme(.dark)
}

#Preview("Still processing") {
    List {
        TodayDashboard(day: SampleData.pendingDay, days: [])
    }
    .preferredColorScheme(.dark)
}
