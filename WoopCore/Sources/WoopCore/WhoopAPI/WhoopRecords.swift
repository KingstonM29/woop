import Foundation

struct WhoopPage<Record: Decodable & Sendable>: Decodable, Sendable {
    var records: [Record]
    var nextToken: String?
}

/// A record's `score_state` together with its `score`, which WHOOP sends only
/// once the state is SCORED.
enum WhoopScore<Value: Decodable & Sendable>: Decodable, Sendable {
    case scored(Value)
    case pending
    case unscorable

    private enum CodingKeys: CodingKey {
        case scoreState, score
    }

    /// Reads from the record itself, where the two fields sit side by side.
    init(from decoder: any Decoder) throws {
        let record = try decoder.container(keyedBy: CodingKeys.self)
        switch try record.decode(ScoreState.self, forKey: .scoreState) {
        case .scored: self = .scored(try record.decode(Value.self, forKey: .score))
        case .pending: self = .pending
        case .unscorable: self = .unscorable
        }
    }

    var state: ScoreState {
        switch self {
        case .scored: .scored
        case .pending: .pending
        case .unscorable: .unscorable
        }
    }

    var value: Value? {
        if case .scored(let value) = self { value } else { nil }
    }
}

struct WhoopCycle: Decodable, Sendable {
    var id: Int
    var start: Date
    var timezoneOffset: WhoopTimezoneOffset
    var stepCount: Int?
}

/// "+hh:mm", "-hh:mm" or "Z".
struct WhoopTimezoneOffset: Decodable, Sendable {
    var seconds: Int

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        if text == "Z" {
            seconds = 0
        } else if let match = text.wholeMatch(of: /([+-])([0-9]{2}):([0-9]{2})/),
                  let hours = Int(match.2), let minutes = Int(match.3) {
            seconds = (match.1 == "-" ? -1 : 1) * (hours * 3600 + minutes * 60)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a timezone offset")
        }
    }
}

struct WhoopRecovery: Decodable, Sendable {
    struct Score: Decodable, Sendable {
        var recoveryScore: Double
        var restingHeartRate: Double
        var hrvRmssdMilli: Double
    }

    var cycleId: Int
    var sleepId: UUID
    var score: WhoopScore<Score>

    private enum CodingKeys: CodingKey {
        case cycleId, sleepId
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        cycleId = try container.decode(Int.self, forKey: .cycleId)
        sleepId = try container.decode(UUID.self, forKey: .sleepId)
        score = try WhoopScore(from: decoder)
    }
}

struct WhoopSleep: Decodable, Sendable {
    struct Score: Decodable, Sendable {
        struct StageSummary: Decodable, Sendable {
            var totalAwakeTimeMilli: Int
            var totalLightSleepTimeMilli: Int
            var totalSlowWaveSleepTimeMilli: Int
            var totalRemSleepTimeMilli: Int
        }

        var stageSummary: StageSummary
    }

    var id: UUID
    var cycleId: Int
    var isNap: Bool
    var start: Date
    /// When the sleep ended. A record without one still counts as a sleep.
    var end: Date?
    var score: WhoopScore<Score>

    private enum CodingKeys: String, CodingKey {
        case id, cycleId, start, end
        case isNap = "nap"
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        cycleId = try container.decode(Int.self, forKey: .cycleId)
        isNap = try container.decode(Bool.self, forKey: .isNap)
        start = try container.decode(Date.self, forKey: .start)
        end = try container.decodeIfPresent(Date.self, forKey: .end)
        score = try WhoopScore(from: decoder)
    }
}
