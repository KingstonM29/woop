import Foundation
import Testing
@testable import WoopCore

@Suite struct DaySummaryJoinTests {
    private func join(
        cycles: [String] = [cycleJSON()], recoveries: [String] = [], sleeps: [String] = []
    ) throws -> [DaySummary] {
        func records<Record: Decodable & Sendable>(_ json: [String]) throws -> [Record] {
            try WhoopJSON.decode(WhoopPage<Record>.self, from: Data(pageJSON(json).utf8)).records
        }
        return try DaySummary.join(
            cycles: records(cycles), recoveries: records(recoveries), sleeps: records(sleeps)
        )
    }

    @Test func joinsACompleteDay() throws {
        let days = try join(recoveries: [recoveryJSON()], sleeps: [sleepJSON()])
        #expect(days == [
            DaySummary(
                id: 501,
                start: Date(timeIntervalSince1970: 1_772_604_620.5),
                timezoneOffset: 7200,
                recoveryState: .scored,
                recoveryPercent: 71,
                restingHeartRate: 58,
                hrvMilliseconds: 48.25,
                sleepState: .scored,
                sleep: SleepStages(rem: 5400.5, deep: 6900, light: 14400, awake: 1200),
                steps: 6421
            )
        ])
    }

    @Test func aDayWithoutRecoveryOrSleepHasNoStates() throws {
        let day = try #require(try join().first)
        #expect(day.recoveryState == nil)
        #expect(day.sleepState == nil)
        #expect(day.recoveryPercent == nil)
        #expect(day.sleep == nil)
    }

    @Test(arguments: [("PENDING_SCORE", ScoreState.pending), ("UNSCORABLE", .unscorable)])
    func anUnscoredRecordCarriesItsStateAndNoNumbers(raw: String, state: ScoreState) throws {
        let scoring = #""score_state": "\#(raw)""#
        let day = try #require(
            try join(recoveries: [recoveryJSON(scoring: scoring)], sleeps: [sleepJSON(scoring: scoring)]).first
        )
        #expect(day.recoveryState == state)
        #expect(day.recoveryPercent == nil)
        #expect(day.restingHeartRate == nil)
        #expect(day.hrvMilliseconds == nil)
        #expect(day.sleepState == state)
        #expect(day.sleep == nil)
    }

    @Test(arguments: [#""score_state": "SCORED""#, #""score_state": "SCORED", "score": null"#])
    func aScoredRecordWithoutAScoreIsUnreadable(scoring: String) {
        #expect(throws: WhoopError.unreadableResponse) { try join(recoveries: [recoveryJSON(scoring: scoring)]) }
        #expect(throws: WhoopError.unreadableResponse) { try join(sleeps: [sleepJSON(scoring: scoring)]) }
    }

    @Test(arguments: [("", nil), (#","step_count": null"#, nil), (#","step_count": 0"#, 0)] as [(String, Int?)])
    func missingStepsAreNotZeroSteps(json: String, steps: Int?) throws {
        #expect(try join(cycles: [cycleJSON(steps: json)]).map(\.steps) == [steps])
    }

    @Test func absurdlyLargeScoresDoNotCrash() throws {
        let scoring = """
            "score_state": "SCORED", "score": {"recovery_score": 1e300,
             "resting_heart_rate": -1e300, "hrv_rmssd_milli": 40.0}
            """
        let day = try #require(try join(recoveries: [recoveryJSON(scoring: scoring)]).first)
        #expect(day.recoveryPercent == nil)
        #expect(day.restingHeartRate == nil)
        #expect(day.hrvMilliseconds == 40)
    }

    // MARK: Which sleep counts

    @Test func napsNeverCount() throws {
        let nap = sleepJSON(
            id: napID, start: "2026-03-04T01:00:00.000Z", nap: true, scoring: scoredSleep(remMilliseconds: 1000)
        )
        let recoveryNamingTheNap = recoveryJSON(sleep: napID)
        #expect(try join(sleeps: [nap]).map(\.sleepState) == [nil])
        #expect(try join(sleeps: [nap, sleepJSON()]).map(\.sleep?.rem) == [5400.5])
        #expect(try join(recoveries: [recoveryNamingTheNap], sleeps: [nap, sleepJSON()]).map(\.sleep?.rem) == [5400.5])
    }

    @Test func theSleepTheRecoveryNamesIsTheMainOne() throws {
        let earlier = sleepJSON(
            id: otherSleepID, start: "2026-03-04T02:00:00.000Z", scoring: scoredSleep(remMilliseconds: 1000)
        )
        let named = sleepJSON()
        #expect(try join(recoveries: [recoveryJSON()], sleeps: [earlier, named]).map(\.sleep?.rem) == [5400.5])
        #expect(try join(sleeps: [named, earlier]).map(\.sleep?.rem) == [1])
    }

    // MARK: Several days

    @Test func matchesRecordsToTheirOwnCycleNewestFirst() throws {
        let days = try join(
            cycles: [cycleJSON(id: 501), cycleJSON(id: 502, start: "2026-03-05T05:00:00Z")],
            recoveries: [recoveryJSON(cycle: 501)],
            sleeps: [sleepJSON(id: otherSleepID, cycle: 502, scoring: scoredSleep(remMilliseconds: 3000))]
        )
        #expect(days.map(\.id) == [502, 501])
        #expect(days.map(\.recoveryPercent) == [nil, 71])
        #expect(days.map(\.sleep?.rem) == [3, nil])
    }

    @Test func aRepeatedRecordGivesOneDayWithItsLatestValues() throws {
        let pending = #""score_state": "PENDING_SCORE""#
        let days = try join(
            cycles: [cycleJSON(steps: #","step_count": 10"#), cycleJSON(steps: #","step_count": 20"#)],
            recoveries: [recoveryJSON(scoring: pending), recoveryJSON()],
            sleeps: [sleepJSON(scoring: pending), sleepJSON()]
        )
        #expect(days.map(\.steps) == [20])
        #expect(days.map(\.recoveryState) == [.scored])
        #expect(days.map(\.sleepState) == [.scored])
    }

    // MARK: Times

    @Test(arguments: [("+05:30", 19800), ("-03:30", -12600), ("-00:30", -1800), ("+00:00", 0), ("Z", 0)])
    func readsTimezoneOffsets(text: String, seconds: Int) throws {
        #expect(try join(cycles: [cycleJSON(offset: text)]).map(\.timezoneOffset) == [seconds])
    }

    @Test(arguments: ["", "0530", "+5:30", "05:30", "UTC"])
    func anUnknownTimezoneOffsetIsUnreadable(text: String) {
        #expect(throws: WhoopError.unreadableResponse) { try join(cycles: [cycleJSON(offset: text)]) }
    }

    @Test(arguments: [
        ("2026-03-04T06:10:20Z", 1_772_604_620),
        ("2026-03-04T06:10:20.250Z", 1_772_604_620.25),
        ("2026-03-04T08:10:20.250+02:00", 1_772_604_620.25),
    ])
    func readsDatesWithAndWithoutFractions(text: String, seconds: TimeInterval) throws {
        #expect(try join(cycles: [cycleJSON(start: text)]).map(\.start) == [Date(timeIntervalSince1970: seconds)])
    }

    @Test func anUnknownDateFormatIsUnreadable() {
        #expect(throws: WhoopError.unreadableResponse) { try join(cycles: [cycleJSON(start: "4 March 2026")]) }
    }
}
