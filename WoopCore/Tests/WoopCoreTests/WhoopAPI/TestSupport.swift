import Foundation
import os
@testable import WoopCore

extension WhoopConfiguration {
    static let example = WhoopConfiguration(infoDictionary: [
        "WhoopClientID": "client+id",
        "WhoopClientSecret": "client&secret",
        "WhoopRedirectScheme": "woop",
    ])!
}

extension WhoopTokens {
    /// Good for an hour after `TestClock` starts.
    static let saved = WhoopTokens(
        access: "access-1", refresh: "refresh-1", expiresAt: TestClock.start.addingTimeInterval(3600)
    )
}

/// Reads a query or form body the way a server does: "+" means a space.
func formFields(_ encoded: String?) -> [String: String] {
    var fields: [String: String] = [:]
    for pair in (encoded ?? "").split(separator: "&") {
        let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            .map { $0.replacing("+", with: " ").removingPercentEncoding! }
        fields[parts[0]] = parts[1]
    }
    return fields
}

final class TestClock: Sendable {
    static let start = Date(timeIntervalSince1970: 1_700_000_000)
    private let time = OSAllocatedUnfairLock(initialState: start)

    var now: Date { time.withLock { $0 } }
    func advance(by seconds: TimeInterval) { time.withLock { $0 += seconds } }
}

final class MemoryTokenStore: WhoopTokenStore {
    private let tokens: OSAllocatedUnfairLock<WhoopTokens?>
    private let loadError: WhoopError?

    init(_ tokens: WhoopTokens?, loadError: WhoopError? = nil) {
        self.tokens = OSAllocatedUnfairLock(initialState: tokens)
        self.loadError = loadError
    }

    var contents: WhoopTokens? { tokens.withLock { $0 } }

    func load() throws -> WhoopTokens? {
        if let loadError { throw loadError }
        return contents
    }
    func save(_ new: WhoopTokens) { tokens.withLock { $0 = new } }
    func delete() { tokens.withLock { $0 = nil } }
}

/// Holds back whoever waits until the test opens it.
actor Gate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        if !isOpen { await withCheckedContinuation { waiters.append($0) } }
    }

    func open() {
        isOpen = true
        waiters.forEach { $0.resume() }
        waiters = []
    }
}

extension WhoopSession {
    /// Starts `count` calls and returns once each has gone as far as it can
    /// without hearing from WHOOP. The calls run on this actor, so by the time
    /// this method gets the actor back after the last one has begun, that one
    /// is waiting too.
    func begin<Value: Sendable>(
        _ count: Int = 1,
        _ call: @escaping @Sendable (isolated WhoopSession) async throws -> Value
    ) async -> [Task<Value, any Error>] {
        let (begun, signal) = AsyncStream.makeStream(of: Void.self)
        let calls = (0..<count).map { _ in
            Task {
                signal.yield()
                return try await call(self)
            }
        }
        for await _ in begun.prefix(count) {}
        return calls
    }
}
