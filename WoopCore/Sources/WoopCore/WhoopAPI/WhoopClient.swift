import Foundation

/// Fetches the owner's days from WHOOP.
public struct WhoopClient: Sendable {
    private let session: WhoopSession

    public init(session: WhoopSession) {
        self.session = session
    }

    /// Every cycle that was still running at `start` or began later, newest
    /// first.
    public func daySummaries(from start: Date) async throws -> [DaySummary] {
        let cycles: [WhoopCycle] = try await records(at: WhoopEndpoints.cyclePath, from: start)
        // The oldest cycle can begin before `start`, and it begins with the
        // sleep that belongs to it.
        guard let oldestStart = cycles.map(\.start).min() else { return [] }
        async let recoveries: [WhoopRecovery] = records(at: WhoopEndpoints.recoveryPath, from: oldestStart)
        async let sleeps: [WhoopSleep] = records(at: WhoopEndpoints.sleepPath, from: oldestStart)
        return try await DaySummary.join(cycles: cycles, recoveries: recoveries, sleeps: sleeps)
    }

    private func records<Record: Decodable & Sendable>(at path: String, from start: Date) async throws -> [Record] {
        var query = [
            "limit": String(WhoopEndpoints.maxPageSize),
            // Whole seconds, rounded down, so the record at `start` is included.
            "start": start.formatted(.iso8601),
        ]
        var records: [Record] = []
        var tokensSeen: Set<String> = []
        while true {
            let page: WhoopPage<Record> = try WhoopJSON.decode(from: await session.get(path, query: query))
            records += page.records
            guard let token = page.nextToken, !token.isEmpty else { return records }
            guard tokensSeen.insert(token).inserted else { throw WhoopError.unreadableResponse }
            query["nextToken"] = token
        }
    }
}
