import Foundation
@testable import WoopCore

// Records as WHOOP sends them, with invented numbers. Each has fields the app
// does not read, as the real ones do.

let nightSleepID = "0a0a0a0a-1111-4222-8333-0123456789ab"
let otherSleepID = "0b0b0b0b-1111-4222-8333-0123456789ab"
let napID = "0c0c0c0c-1111-4222-8333-0123456789ab"

func cycleJSON(
    id: Int = 501,
    start: String = "2026-03-04T06:10:20.500Z",
    offset: String = "+02:00",
    steps: String = #","step_count": 6421"#
) -> String {
    """
    {"id": \(id), "user_id": 7, "start": "\(start)", "timezone_offset": "\(offset)",
     "score_state": "SCORED", "score": {"strain": 9.1, "kilojoule": 7000.5}\(steps)}
    """
}

let scoredRecovery = """
    "score_state": "SCORED", "score": {"user_calibrating": false, "recovery_score": 71.0,
     "resting_heart_rate": 57.5, "hrv_rmssd_milli": 48.25, "spo2_percentage": 96.5}
    """

func recoveryJSON(cycle: Int = 501, sleep: String = nightSleepID, scoring: String = scoredRecovery) -> String {
    #"{"cycle_id": \#(cycle), "sleep_id": "\#(sleep)", "user_id": 7, \#(scoring)}"#
}

func scoredSleep(remMilliseconds: Int = 5_400_500) -> String {
    """
    "score_state": "SCORED", "score": {"sleep_performance_percentage": 83.0, "stage_summary": {
     "total_in_bed_time_milli": 27900500, "total_awake_time_milli": 1200000,
     "total_light_sleep_time_milli": 14400000, "total_slow_wave_sleep_time_milli": 6900000,
     "total_rem_sleep_time_milli": \(remMilliseconds), "disturbance_count": 4}}
    """
}

func sleepJSON(
    id: String = nightSleepID,
    cycle: Int = 501,
    start: String = "2026-03-04T06:10:20.500Z",
    end: String? = "2026-03-04T13:55:20.500Z",
    nap: Bool = false,
    scoring: String = scoredSleep()
) -> String {
    let end = end.map { #""end": "\#($0)", "# } ?? ""
    return """
    {"id": "\(id)", "cycle_id": \(cycle), "user_id": 7, "start": "\(start)",
     \(end)"timezone_offset": "+02:00", "nap": \(nap), \(scoring)}
    """
}

func pageJSON(_ records: [String], next: String? = nil) -> String {
    let token = next.map { #", "next_token": "\#($0)""# } ?? ""
    return #"{"records": [\#(records.joined(separator: ","))]\#(token)}"#
}
