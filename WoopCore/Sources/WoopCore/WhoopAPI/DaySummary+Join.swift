import Foundation

extension DaySummary {
    /// One summary per cycle, newest first. A record that shifted onto the
    /// next page while paging can appear twice; the later copy counts.
    ///
    /// A cycle's main sleep is the one its recovery names, or else its
    /// earliest sleep that is not a nap (the sleep that starts the cycle).
    /// The main sleep supplies the stages and, by its end, the wake time.
    static func join(cycles: [WhoopCycle], recoveries: [WhoopRecovery], sleeps: [WhoopSleep]) -> [DaySummary] {
        let recoveryByCycle = latest(recoveries, by: \.cycleId)
        let sleepsByCycle = Dictionary(
            grouping: latest(sleeps, by: \.id).values.filter { !$0.isNap }, by: \.cycleId
        )
        return latest(cycles, by: \.id).values
            .sorted { $0.start > $1.start }
            .map { cycle in
                let recovery = recoveryByCycle[cycle.id]
                let sleeps = sleepsByCycle[cycle.id] ?? []
                let mainSleep = sleeps.first { $0.id == recovery?.sleepId } ?? sleeps.min { $0.start < $1.start }
                return DaySummary(cycle: cycle, recovery: recovery, mainSleep: mainSleep)
            }
    }

    private init(cycle: WhoopCycle, recovery: WhoopRecovery?, mainSleep: WhoopSleep?) {
        let recoveryScore = recovery?.score.value
        self.init(
            id: cycle.id,
            start: cycle.start,
            timezoneOffset: cycle.timezoneOffset.seconds,
            recoveryState: recovery?.score.state,
            recoveryPercent: recoveryScore.flatMap { Int(exactly: $0.recoveryScore.rounded()) },
            restingHeartRate: recoveryScore.flatMap { Int(exactly: $0.restingHeartRate.rounded()) },
            hrvMilliseconds: recoveryScore?.hrvRmssdMilli,
            sleepState: mainSleep?.score.state,
            sleep: (mainSleep?.score.value?.stageSummary).map(SleepStages.init),
            steps: cycle.stepCount,
            wakeTime: mainSleep?.end
        )
    }
}

extension SleepStages {
    fileprivate init(_ summary: WhoopSleep.Score.StageSummary) {
        self.init(
            rem: TimeInterval(summary.totalRemSleepTimeMilli) / 1000,
            deep: TimeInterval(summary.totalSlowWaveSleepTimeMilli) / 1000,
            light: TimeInterval(summary.totalLightSleepTimeMilli) / 1000,
            awake: TimeInterval(summary.totalAwakeTimeMilli) / 1000
        )
    }
}

private func latest<Record, Key: Hashable>(_ records: [Record], by key: (Record) -> Key) -> [Key: Record] {
    Dictionary(records.map { (key($0), $0) }, uniquingKeysWith: { $1 })
}
