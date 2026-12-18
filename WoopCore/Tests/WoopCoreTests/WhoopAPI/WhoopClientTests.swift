import Foundation
import Testing
@testable import WoopCore

@Suite(.timeLimit(.minutes(1))) struct WhoopClientTests {
    private let start = Date(timeIntervalSince1970: 1_772_600_000.75)  // 2026-03-04T04:53:20.750Z

    private func client(_ whoop: FakeWhoop) -> WhoopClient {
        WhoopClient(session: WhoopSession(
            configuration: .example, transport: whoop, store: MemoryTokenStore(.saved), now: { TestClock.start }
        ))
    }

    /// A WHOOP that answers each path with its pages. The token for page n+1
    /// is "page+n", so it only works if the "+" survives the trip.
    private func whoop(cycles: [[String]], recoveries: [[String]] = [[]], sleeps: [[String]] = [[]]) -> FakeWhoop {
        let pages = ["cycle": cycles, "recovery": recoveries, "sleep": sleeps]
        return FakeWhoop { request in
            let pages = pages[request.url!.lastPathComponent]!
            let token = request.query["nextToken"]
            guard let index = token == nil ? 0 : (1..<pages.count).first(where: { token == "page+\($0)" }) else {
                return .init(status: 400)
            }
            let next = index + 1 < pages.count ? "page+\(index + 1)" : nil
            return .init(body: pageJSON(pages[index], next: next))
        }
    }

    @Test func fetchesAndJoinsTheDays() async throws {
        let whoop = whoop(cycles: [[cycleJSON()]], recoveries: [[recoveryJSON()]], sleeps: [[sleepJSON()]])
        let days = try await client(whoop).daySummaries(from: start)

        #expect(days.map(\.id) == [501])
        #expect(days.first?.recoveryPercent == 71)
        #expect(days.first?.sleep?.rem == 5400.5)
        #expect(days.first?.steps == 6421)
    }

    @Test func asksForRecoveriesAndSleepsFromTheStartOfTheOldestCycle() async throws {
        let whoop = whoop(cycles: [[
            cycleJSON(id: 502, start: "2026-03-04T06:10:20.500Z"),
            cycleJSON(id: 501, start: "2026-03-03T05:30:40.900Z"),
        ]])
        _ = try await client(whoop).daySummaries(from: start)

        let requests = await whoop.requests
        #expect(requests.map { $0.url!.path() }.first == "/developer/v2/cycle")
        #expect(requests.first?.query == ["limit": "25", "start": "2026-03-04T04:53:20Z"])
        #expect(Set(requests.dropFirst().map { $0.url!.path() }) == [
            "/developer/v2/recovery", "/developer/v2/activity/sleep",
        ])
        #expect(requests.dropFirst().allSatisfy { $0.query == ["limit": "25", "start": "2026-03-03T05:30:40Z"] })
    }

    @Test func fetchesRecoveriesAndSleepsAtTheSameTime() async throws {
        let bothAsked = Gate()
        let whoop = FakeWhoop { request in
            if request.url!.lastPathComponent == "cycle" { return .init(body: pageJSON([cycleJSON()])) }
            await bothAsked.wait()
            return .init(body: pageJSON([]))
        }
        async let days = client(whoop).daySummaries(from: start)
        await whoop.waitForRequests(3)
        await bothAsked.open()
        #expect(try await days.count == 1)
    }

    @Test func noCyclesMeansNoDaysAndNoMoreRequests() async throws {
        let whoop = whoop(cycles: [[]])
        #expect(try await client(whoop).daySummaries(from: start).isEmpty)
        #expect(await whoop.requests.count == 1)
    }

    @Test func followsEveryPage() async throws {
        let whoop = whoop(
            cycles: [
                [cycleJSON(id: 503, start: "2026-03-06T06:00:00Z")],
                [cycleJSON(id: 502, start: "2026-03-05T06:00:00Z")],
                [cycleJSON(id: 501, start: "2026-03-04T06:00:00Z")],
            ],
            recoveries: [[recoveryJSON(cycle: 503)], [recoveryJSON(cycle: 501)]]
        )
        let days = try await client(whoop).daySummaries(from: start)
        #expect(days.map(\.id) == [503, 502, 501])
        #expect(days.map(\.recoveryPercent) == [71, nil, 71])
    }

    @Test func anEmptyNextTokenIsTheLastPage() async throws {
        let whoop = FakeWhoop { _ in .init(body: pageJSON([], next: "")) }
        #expect(try await client(whoop).daySummaries(from: start).isEmpty)
        #expect(await whoop.requests.count == 1)
    }

    @Test func aRepeatedNextTokenFailsInsteadOfLoopingForever() async throws {
        let whoop = FakeWhoop { _ in .init(body: pageJSON([cycleJSON()], next: "again")) }
        await #expect(throws: WhoopError.unreadableResponse) {
            try await client(whoop).daySummaries(from: start)
        }
        #expect(await whoop.requests.count == 2)
    }

    @Test func aRecordRepeatedOnTheNextPageGivesOneDay() async throws {
        let whoop = whoop(
            cycles: [[cycleJSON()], [cycleJSON()]],
            recoveries: [[recoveryJSON()], [recoveryJSON()]],
            sleeps: [[sleepJSON()], [sleepJSON()]]
        )
        let days = try await client(whoop).daySummaries(from: start)
        #expect(days.map(\.id) == [501])
        #expect(days.map(\.sleep?.rem) == [5400.5])
    }

    @Test(arguments: ["", "not json", "{}", #"{"records": [{"id": "not a number"}]}"#])
    func aReplyThatIsNotAPageIsUnreadable(body: String) async {
        let whoop = FakeWhoop { _ in .init(body: body) }
        await #expect(throws: WhoopError.unreadableResponse) {
            try await client(whoop).daySummaries(from: start)
        }
    }

    @Test func aFailedSleepRequestFailsTheWholeFetch() async {
        let whoop = FakeWhoop { request in
            switch request.url!.lastPathComponent {
            case "cycle": .init(body: pageJSON([cycleJSON()]))
            case "sleep": .init(status: 502)
            default: .init(body: pageJSON([]))
            }
        }
        await #expect(throws: WhoopError.serverStatus(502)) {
            try await client(whoop).daySummaries(from: start)
        }
    }
}
