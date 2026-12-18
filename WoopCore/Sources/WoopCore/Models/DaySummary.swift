import Foundation

/// Whether WHOOP has finished working out a number. Mirrors `score_state` in
/// the WHOOP API.
public enum ScoreState: String, Codable, Sendable {
    case scored = "SCORED"
    case pending = "PENDING_SCORE"
    case unscorable = "UNSCORABLE"
}

/// Time spent in each sleep stage, in seconds. "Deep" is what WHOOP calls
/// slow wave sleep.
public struct SleepStages: Equatable, Codable, Sendable {
    public var rem: TimeInterval
    public var deep: TimeInterval
    public var light: TimeInterval
    public var awake: TimeInterval

    public init(rem: TimeInterval, deep: TimeInterval, light: TimeInterval, awake: TimeInterval) {
        self.rem = rem
        self.deep = deep
        self.light = light
        self.awake = awake
    }

    /// Time actually asleep: every stage except awake.
    public var asleep: TimeInterval { rem + deep + light }
}

/// Everything the Today screen and one row of History show for one WHOOP
/// cycle (one wake-to-wake "day"). This is the shape the screens read and the
/// store hands out; the API client's job is to produce it.
///
/// A nil value means WHOOP has no number for it (not yet, or not at all);
/// the matching state says which.
public struct DaySummary: Equatable, Identifiable, Codable, Sendable {
    /// The WHOOP cycle id.
    public var id: Int
    /// When the cycle started.
    public var start: Date
    /// Offset from UTC in seconds at the start of the cycle, used to label
    /// the day with the local date.
    public var timezoneOffset: Int

    public var recoveryState: ScoreState?
    public var recoveryPercent: Int?
    public var restingHeartRate: Int?
    /// Heart rate variability (RMSSD) in milliseconds.
    public var hrvMilliseconds: Double?

    public var sleepState: ScoreState?
    public var sleep: SleepStages?

    /// Steps since waking. WHOOP counts per cycle, not per calendar day.
    public var steps: Int?

    public init(
        id: Int,
        start: Date,
        timezoneOffset: Int,
        recoveryState: ScoreState? = nil,
        recoveryPercent: Int? = nil,
        restingHeartRate: Int? = nil,
        hrvMilliseconds: Double? = nil,
        sleepState: ScoreState? = nil,
        sleep: SleepStages? = nil,
        steps: Int? = nil
    ) {
        self.id = id
        self.start = start
        self.timezoneOffset = timezoneOffset
        self.recoveryState = recoveryState
        self.recoveryPercent = recoveryPercent
        self.restingHeartRate = restingHeartRate
        self.hrvMilliseconds = hrvMilliseconds
        self.sleepState = sleepState
        self.sleep = sleep
        self.steps = steps
    }
}
