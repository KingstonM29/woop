import Foundation
import Testing
@testable import WoopCore

/// Uses the Mac's real Keychain, under a service name no other run shares.
@Suite final class KeychainTokenStoreTests {
    private let service = "woop.tests.\(UUID().uuidString)"
    private let store: KeychainTokenStore

    private let first = WhoopTokens(
        access: "access-1", refresh: "refresh-1", expiresAt: Date(timeIntervalSince1970: 1_000.5)
    )
    private let second = WhoopTokens(
        access: "access-2", refresh: "refresh-2", expiresAt: Date(timeIntervalSince1970: 2_000)
    )

    init() {
        store = KeychainTokenStore(service: service)
    }

    deinit {
        try? store.delete()
    }

    @Test func loadsNothingBeforeTheFirstSave() throws {
        #expect(try store.load() == nil)
    }

    @Test func savedTokensSurviveInANewStore() throws {
        try store.save(first)
        #expect(try KeychainTokenStore(service: service).load() == first)
    }

    @Test func savingAgainReplacesTheTokens() throws {
        try store.save(first)
        try store.save(second)
        #expect(try store.load() == second)
    }

    @Test func deletingRemovesTheTokens() throws {
        try store.save(first)
        try store.delete()
        #expect(try store.load() == nil)
    }

    @Test func deletingNothingSucceeds() throws {
        try store.delete()
        try store.delete()
    }
}
