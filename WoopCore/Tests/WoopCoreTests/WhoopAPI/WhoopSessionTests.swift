import Foundation
import Testing
@testable import WoopCore

@Suite(.timeLimit(.minutes(1))) struct WhoopSessionTests {
    private let clock = TestClock()
    private let store = MemoryTokenStore(.saved)

    private func session(_ whoop: FakeWhoop, store: MemoryTokenStore? = nil) -> WhoopSession {
        WhoopSession(
            configuration: .example, transport: whoop, store: store ?? self.store, now: { [clock] in clock.now }
        )
    }

    private func tokens(_ generation: Int) -> WhoopTokens {
        WhoopTokens(
            access: "access-\(generation)",
            refresh: "refresh-\(generation)",
            expiresAt: clock.now.addingTimeInterval(3600)
        )
    }

    // MARK: Signing in

    @Test func signingInTradesTheCodeForTokensAndSavesThem() async throws {
        let store = MemoryTokenStore(nil)
        let whoop = FakeWhoop()
        let session = session(whoop, store: store)
        #expect(try await session.isSignedIn == false)

        try await session.signIn(code: "made+up/code")

        let request = try #require(await whoop.requests.first)
        #expect(request.url?.absoluteString == "https://api.prod.whoop.com/oauth/oauth2/token")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/x-www-form-urlencoded")
        #expect(request.form == [
            "grant_type": "authorization_code",
            "code": "made+up/code",
            "redirect_uri": "woop://oauth/callback",
            "client_id": "client+id",
            "client_secret": "client&secret",
        ])
        #expect(store.contents == tokens(2))
        #expect(try await session.isSignedIn)
    }

    @Test func aRefusedCodeLeavesNobodySignedIn() async throws {
        let store = MemoryTokenStore(nil)
        let session = session(FakeWhoop { _ in .init(status: 400) }, store: store)
        await #expect(throws: WhoopError.serverStatus(400)) { try await session.signIn(code: "made-up") }
        #expect(store.contents == nil)
    }

    @Test func aTokenReplyWithoutTokensIsUnreadable() async throws {
        let store = MemoryTokenStore(nil)
        let session = session(FakeWhoop { _ in .init(body: #"{"access_token": "access-2"}"#) }, store: store)
        await #expect(throws: WhoopError.unreadableResponse) { try await session.signIn(code: "made-up") }
        #expect(store.contents == nil)
    }

    // MARK: Requests

    @Test func sendsTheAccessTokenAndEscapesTheQuery() async throws {
        let whoop = FakeWhoop()
        let data = try await session(whoop).get("/v2/cycle", query: ["nextToken": "a+b/c=&d"])

        #expect(data == Data("made-up data".utf8))
        let request = try #require(await whoop.requests.first)
        #expect(request.url?.absoluteString.hasPrefix("https://api.prod.whoop.com/developer/v2/cycle?") == true)
        #expect(request.query == ["nextToken": "a+b/c=&d"])
        #expect(request.accessToken == "access-1")
    }

    @Test func sendsNothingWhenNobodyIsSignedIn() async throws {
        let whoop = FakeWhoop()
        let session = session(whoop, store: MemoryTokenStore(nil))
        await #expect(throws: WhoopError.notSignedIn) { try await session.get("/v2/cycle", query: [:]) }
        #expect(await whoop.requests.isEmpty)
    }

    @Test func passesOnOtherStatuses() async throws {
        let session = session(FakeWhoop { _ in .init(status: 503) })
        await #expect(throws: WhoopError.serverStatus(503)) { try await session.get("/v2/cycle", query: [:]) }
    }

    @Test func passesOnConnectionFailures() async throws {
        let session = session(FakeWhoop { _ in throw URLError(.notConnectedToInternet) })
        let error = await #expect(throws: URLError.self) { try await session.get("/v2/cycle", query: [:]) }
        #expect(error?.code == .notConnectedToInternet)
    }

    // MARK: Refreshing

    @Test func refreshesAnExpiredTokenBeforeUsingIt() async throws {
        var expired = WhoopTokens.saved
        expired.refresh = "re+fresh/1="
        expired.expiresAt = clock.now
        let store = MemoryTokenStore(expired)
        let whoop = FakeWhoop { $0.isTokenRequest ? .tokens(2) : .init(body: "made-up data") }

        _ = try await session(whoop, store: store).get("/v2/cycle", query: [:])

        let requests = await whoop.requests
        #expect(requests.count == 2)
        #expect(requests.first?.form == [
            "grant_type": "refresh_token",
            "refresh_token": "re+fresh/1=",
            "client_id": "client+id",
            "client_secret": "client&secret",
            "scope": "offline",
        ])
        #expect(requests.last?.accessToken == "access-2")
        #expect(store.contents == tokens(2))
    }

    @Test func savesTheNewTokensBeforeUsingThem() async throws {
        clock.advance(by: 3600)
        let whoop = FakeWhoop { [store] request in
            if request.accessToken == "access-2" { #expect(store.contents?.refresh == "refresh-2") }
            return nil
        }
        _ = try await session(whoop).get("/v2/cycle", query: [:])
        #expect(await whoop.requests.last?.accessToken == "access-2")
    }

    @Test func callersWhoFindTheTokenExpiredShareOneRefresh() async throws {
        clock.advance(by: 3600)
        let refresh = Gate()
        let whoop = FakeWhoop { request in
            if request.isTokenRequest { await refresh.wait() }
            return nil
        }
        let calls = await session(whoop).begin(20) { try await $0.get("/v2/cycle", query: [:]) }
        await refresh.open()

        for call in calls { #expect(try await call.value == Data("made-up data".utf8)) }
        #expect(await whoop.requests.count(where: \.isTokenRequest) == 1)
        #expect(await whoop.requests.count == 21)
    }

    @Test func callersWhoAreAllRejectedShareOneRefresh() async throws {
        let rejections = Gate()
        let whoop = FakeWhoop(accessRevoked: true) { request in
            if request.accessToken == "access-1" { await rejections.wait() }
            return nil
        }
        let calls = await session(whoop).begin(20) { try await $0.get("/v2/cycle", query: [:]) }
        await whoop.waitForRequests(20)
        await rejections.open()

        for call in calls { #expect(try await call.value == Data("made-up data".utf8)) }
        #expect(await whoop.requests.count(where: \.isTokenRequest) == 1)
        #expect(await whoop.requests.count == 41)
    }

    @Test func aLateRejectionOfAReplacedTokenUsesTheNewOne() async throws {
        let lateRejection = Gate()
        let whoop = FakeWhoop(accessRevoked: true) { request in
            if request.url?.path().hasSuffix("sleep") == true { await lateRejection.wait() }
            return nil
        }
        let session = session(whoop)
        let late = await session.begin { try await $0.get("/v2/activity/sleep", query: [:]) }
        await whoop.waitForRequests(1)

        _ = try await session.get("/v2/cycle", query: [:])
        #expect(store.contents == tokens(2))
        await lateRejection.open()

        #expect(try await late[0].value == Data("made-up data".utf8))
        #expect(await whoop.requests.count(where: \.isTokenRequest) == 1)
        #expect(store.contents == tokens(2))
    }

    @Test func aCallDuringARefreshWaitsForTheNewToken() async throws {
        let refresh = Gate()
        let whoop = FakeWhoop(accessRevoked: true) { request in
            if request.isTokenRequest { await refresh.wait() }
            return nil
        }
        let session = session(whoop)
        let first = await session.begin { try await $0.get("/v2/cycle", query: [:]) }
        await whoop.waitForRequests(2)
        let second = await session.begin { try await $0.get("/v2/recovery", query: [:]) }
        await refresh.open()

        _ = try await first[0].value
        _ = try await second[0].value
        let recoveries = await whoop.requests.filter { $0.url?.path().hasSuffix("recovery") == true }
        #expect(recoveries.map(\.accessToken) == ["access-2"])
    }

    @Test func cancellingTheCallerThatStartedARefreshDoesNotLoseTheNewTokens() async throws {
        clock.advance(by: 3600)
        let refresh = Gate()
        let whoop = FakeWhoop { request in
            if request.isTokenRequest { await refresh.wait() }
            return nil
        }
        let session = session(whoop)
        let cancelled = await session.begin { try await $0.get("/v2/cycle", query: [:]) }
        await whoop.waitForRequests(1)
        let waiting = await session.begin { try await $0.get("/v2/recovery", query: [:]) }

        cancelled[0].cancel()
        await refresh.open()

        #expect(try await waiting[0].value == Data("made-up data".utf8))
        await #expect(throws: CancellationError.self) { try await cancelled[0].value }
        #expect(store.contents == tokens(2))
        #expect(await whoop.requests.count(where: \.isTokenRequest) == 1)
    }

    @Test func aNewTokenThatIsAlsoRejectedEndsInReconnect() async throws {
        let whoop = FakeWhoop { $0.isTokenRequest ? nil : .init(status: 401) }
        await #expect(throws: WhoopError.reconnectRequired) {
            try await session(whoop).get("/v2/cycle", query: [:])
        }
        #expect(await whoop.requests.map(\.accessToken) == ["access-1", nil, "access-2"])
    }

    @Test(arguments: [400, 401])
    func aRefusedRefreshAsksToReconnectAndStaysConnected(status: Int) async throws {
        clock.advance(by: 3600)
        let whoop = FakeWhoop { _ in .init(status: status) }
        await #expect(throws: WhoopError.reconnectRequired) {
            try await session(whoop).get("/v2/cycle", query: [:])
        }
        #expect(await whoop.requests.count == 1)
        #expect(store.contents == .saved)
        #expect(try await session(FakeWhoop()).isSignedIn)
    }

    @Test(arguments: [
        (429, WhoopError.rateLimited(retryAt: TestClock.start.addingTimeInterval(3660))),
        (500, .serverStatus(500)),
    ])
    func aTemporaryRefreshFailureIsNotAReconnect(status: Int, expected: WhoopError) async throws {
        clock.advance(by: 3600)
        let whoop = FakeWhoop { _ in .init(status: status) }
        let session = session(whoop)
        await #expect(throws: expected) { try await session.get("/v2/cycle", query: [:]) }
        #expect(store.contents == .saved)

        await whoop.follow { _ in nil }
        clock.advance(by: 60)
        #expect(try await session.get("/v2/cycle", query: [:]) == Data("made-up data".utf8))
    }

    @Test func losingTheConnectionDuringARefreshIsNotAReconnect() async throws {
        clock.advance(by: 3600)
        let whoop = FakeWhoop { _ in throw URLError(.networkConnectionLost) }
        let session = session(whoop)
        let error = await #expect(throws: URLError.self) { try await session.get("/v2/cycle", query: [:]) }
        #expect(error?.code == .networkConnectionLost)
        #expect(store.contents == .saved)

        await whoop.follow { _ in nil }
        #expect(try await session.get("/v2/cycle", query: [:]) == Data("made-up data".utf8))
    }

    // MARK: Refreshes that finish too late

    @Test func aRefreshThatFinishesAfterSigningOutSavesNothing() async throws {
        clock.advance(by: 3600)
        let refresh = Gate()
        let whoop = FakeWhoop { request in
            if request.isTokenRequest { await refresh.wait() }
            return nil
        }
        let session = session(whoop)
        let call = await session.begin { try await $0.get("/v2/cycle", query: [:]) }
        let signOut = await session.begin { try await $0.signOut() }
        #expect(try await session.isSignedIn == false)
        await refresh.open()

        try await signOut[0].value
        await #expect(throws: WhoopError.notSignedIn) { try await call[0].value }
        #expect(store.contents == nil)
        // The old token was already spent, so the revoke needs the new one.
        #expect(await whoop.requests.map(\.httpMethod) == ["POST", "DELETE"])
        #expect(await whoop.requests.last?.accessToken == "access-2")
    }

    @Test func aRefreshThatFinishesAfterANewSignInDoesNotReplaceIt() async throws {
        clock.advance(by: 3600)
        let refresh = Gate()
        let whoop = FakeWhoop { request in
            if request.form["grant_type"] == "refresh_token" {
                await refresh.wait()
                return .tokens(99)
            }
            return nil
        }
        let session = session(whoop)
        let call = await session.begin { try await $0.get("/v2/cycle", query: [:]) }
        await whoop.waitForRequests(1)
        try await session.signIn(code: "made-up")
        #expect(store.contents == tokens(2))
        await refresh.open()

        #expect(try await call[0].value == Data("made-up data".utf8))
        #expect(store.contents == tokens(2))
        #expect(await whoop.requests.last?.accessToken == "access-2")
    }

    @Test func aRefreshThatIsRefusedAfterANewSignInDoesNotAskToReconnect() async throws {
        clock.advance(by: 3600)
        let refresh = Gate()
        let whoop = FakeWhoop { request in
            guard request.form["grant_type"] == "refresh_token" else { return nil }
            await refresh.wait()
            return .init(status: 400)
        }
        let session = session(whoop)
        let call = await session.begin { try await $0.get("/v2/cycle", query: [:]) }
        await whoop.waitForRequests(1)
        try await session.signIn(code: "made-up")
        await refresh.open()

        #expect(try await call[0].value == Data("made-up data".utf8))
        #expect(store.contents == tokens(2))
    }

    // MARK: Rate limits

    @Test(arguments: [(nil, 60), ("5", 60), ("300", 300), ("soon", 60)] as [(String?, TimeInterval)])
    func aRateLimitStopsEveryRequestUntilItEnds(reset: String?, pause: TimeInterval) async throws {
        let whoop = FakeWhoop { _ in .init(status: 429, headers: reset.map { ["X-RateLimit-Reset": $0] } ?? [:]) }
        let session = session(whoop)
        let limited = WhoopError.rateLimited(retryAt: clock.now.addingTimeInterval(pause))
        await #expect(throws: limited) { try await session.get("/v2/cycle", query: [:]) }

        await whoop.follow { _ in nil }
        clock.advance(by: pause - 1)
        await #expect(throws: limited) { try await session.get("/v2/recovery", query: [:]) }
        await #expect(throws: limited) { try await session.signIn(code: "made-up") }
        #expect(await whoop.requests.count == 1)

        clock.advance(by: 1)
        #expect(try await session.get("/v2/cycle", query: [:]) == Data("made-up data".utf8))
    }

    @Test func aShorterRateLimitDoesNotCutALongerOneShort() async throws {
        let shorter = Gate()
        let whoop = FakeWhoop { request in
            if request.url?.path().hasSuffix("sleep") == true {
                await shorter.wait()
                return .init(status: 429)
            }
            return .init(status: 429, headers: ["X-RateLimit-Reset": "300"])
        }
        let session = session(whoop)
        let limited = WhoopError.rateLimited(retryAt: clock.now.addingTimeInterval(300))
        let sleep = await session.begin { try await $0.get("/v2/activity/sleep", query: [:]) }
        await whoop.waitForRequests(1)
        await #expect(throws: limited) { try await session.get("/v2/cycle", query: [:]) }
        await shorter.open()
        await #expect(throws: limited) { try await sleep[0].value }
    }

    // MARK: Signing out

    @Test func signingOutRevokesAccessAndForgetsTheTokens() async throws {
        let whoop = FakeWhoop()
        let session = session(whoop)
        try await session.signOut()

        let requests = await whoop.requests
        #expect(requests.map(\.httpMethod) == ["DELETE"])
        #expect(requests.first?.url?.absoluteString == "https://api.prod.whoop.com/developer/v2/user/access")
        #expect(requests.first?.accessToken == "access-1")
        #expect(store.contents == nil)
        #expect(try await session.isSignedIn == false)
    }

    @Test func aRejectedRevokeIsRetriedWithANewToken() async throws {
        let whoop = FakeWhoop(accessRevoked: true)
        try await session(whoop).signOut()
        #expect(await whoop.requests.map(\.httpMethod) == ["DELETE", "POST", "DELETE"])
        #expect(store.contents == nil)
    }

    @Test func aFailedRevokeIsReportedButStillSignsOut() async throws {
        await #expect(throws: WhoopError.serverStatus(500)) {
            try await session(FakeWhoop { _ in .init(status: 500) }).signOut()
        }
        #expect(store.contents == nil)
    }

    @Test func signingOutOfflineStillForgetsTheTokens() async throws {
        await #expect(throws: URLError.self) {
            try await session(FakeWhoop { _ in throw URLError(.notConnectedToInternet) }).signOut()
        }
        #expect(store.contents == nil)
    }

    @Test func signingOutForgetsTokensThatCannotBeRead() async throws {
        let store = MemoryTokenStore(.saved, loadError: .keychain(-1))
        await #expect(throws: WhoopError.keychain(-1)) {
            try await session(FakeWhoop(), store: store).signOut()
        }
        #expect(store.contents == nil)
    }

    @Test func signingOutWhenNobodyIsSignedInDoesNothing() async throws {
        let whoop = FakeWhoop()
        try await session(whoop, store: MemoryTokenStore(nil)).signOut()
        #expect(await whoop.requests.isEmpty)
    }
}
