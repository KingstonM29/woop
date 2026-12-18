import SwiftUI
import WoopCore

/// The rows for one WHOOP day. Used inside a `List` by Today and by the
/// History day detail, so both always show a day the same way.
struct DaySummarySections: View {
    /// Explains why steps do not match a midnight-to-midnight count.
    static let stepsNote = "Counted from when you fell asleep, the way WHOOP counts a day."

    let day: DaySummary

    var body: some View {
        Section {
            HStack(alignment: .firstTextBaseline) {
                Text("Recovery")
                    .font(.headline)
                Spacer()
                if let percent = day.recoveryPercent {
                    Text(DisplayFormat.percent(percent))
                        .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                } else {
                    Text(DisplayFormat.placeholder(for: day.recoveryState))
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
        }

        Section("Sleep") {
            if let sleep = day.sleep {
                MetricRow("Asleep", DisplayFormat.duration(sleep.asleep), emphasised: true)
                MetricRow("REM", DisplayFormat.duration(sleep.rem))
                MetricRow("Deep", DisplayFormat.duration(sleep.deep))
                MetricRow("Light", DisplayFormat.duration(sleep.light))
                MetricRow("Awake", DisplayFormat.duration(sleep.awake))
            } else {
                MetricRow("Asleep", nil, placeholder: DisplayFormat.placeholder(for: day.sleepState))
            }
        }

        Section {
            MetricRow("Steps", day.steps.map { DisplayFormat.steps($0) })
        } footer: {
            Text(Self.stepsNote)
        }

        Section("Heart") {
            MetricRow(
                "Resting heart rate",
                day.restingHeartRate.map { "\($0) bpm" },
                placeholder: DisplayFormat.placeholder(for: day.recoveryState)
            )
            MetricRow(
                "HRV",
                day.hrvMilliseconds.map { "\(DisplayFormat.hrv($0)) ms" },
                placeholder: DisplayFormat.placeholder(for: day.recoveryState)
            )
        }
    }
}

/// A label on the left and a number on the right. Shows the placeholder in a
/// quieter style when there is no number.
struct MetricRow: View {
    private let label: String
    private let value: String?
    private let placeholder: String
    private let emphasised: Bool

    init(_ label: String, _ value: String?, placeholder: String = "–", emphasised: Bool = false) {
        self.label = label
        self.value = value
        self.placeholder = placeholder
        self.emphasised = emphasised
    }

    var body: some View {
        LabeledContent {
            if let value {
                Text(value)
                    .monospacedDigit()
                    .fontWeight(emphasised ? .semibold : .regular)
                    .foregroundStyle(.primary)
            } else {
                Text(placeholder)
                    .foregroundStyle(.secondary)
            }
        } label: {
            Text(label)
                .fontWeight(emphasised ? .semibold : .regular)
        }
    }
}

#Preview("Scored day") {
    List {
        DaySummarySections(day: SampleData.days(count: 1, endingAt: .now)[0])
    }
}

#Preview("Still processing") {
    List {
        DaySummarySections(day: SampleData.pendingDay)
    }
}
