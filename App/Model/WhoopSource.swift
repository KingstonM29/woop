import Foundation
import WoopCore

/// Where the app gets the owner's WHOOP account and days from. `AppModel`
/// talks to this and nothing else, so the screens work the same on the real
/// API and on sample data.
protocol WhoopSource: Sendable {
    /// True when the numbers are made up, so the screens can say so.
    var isSample: Bool { get }
    /// False when no WHOOP developer key was filled in at build time.
    var isConfigured: Bool { get }

    func isSignedIn() async -> Bool
    /// The sign-in page to open, or nil when there is nothing to sign in to.
    func makeSignInRequest() -> WhoopSignInRequest?
    /// Finishes a sign-in with the URL the sign-in page came back on.
    func completeSignIn(_ request: WhoopSignInRequest?, callback: URL?) async throws
    func signOut() async throws
    func loadDays() async throws -> [DaySummary]
}

/// The real WHOOP API, through the owner's own WHOOP developer app.
struct LiveWhoopSource: WhoopSource {
    let isSample = false
    let isConfigured = true

    /// How far back each fetch reaches.
    static let historyWindow: TimeInterval = 30 * 24 * 60 * 60

    private let configuration: WhoopConfiguration
    private let session: WhoopSession
    private let client: WhoopClient

    init(configuration: WhoopConfiguration) {
        self.configuration = configuration
        // One session for the whole app: two could spend the same one-use
        // refresh token.
        session = WhoopSession(configuration: configuration)
        client = WhoopClient(session: session)
    }

    func isSignedIn() async -> Bool {
        (try? await session.isSignedIn) ?? false
    }

    func makeSignInRequest() -> WhoopSignInRequest? {
        WhoopSignInRequest(configuration: configuration)
    }

    func completeSignIn(_ request: WhoopSignInRequest?, callback: URL?) async throws {
        guard let request, let callback else { throw WhoopError.signInCallbackMalformed }
        try await session.signIn(code: request.authorizationCode(from: callback))
    }

    func signOut() async throws {
        try await session.signOut()
    }

    func loadDays() async throws -> [DaySummary] {
        try await client.daySummaries(from: Date.now.addingTimeInterval(-Self.historyWindow))
    }
}

/// Stands in when `Config/Secrets.xcconfig` was not filled in. Nothing works
/// until the owner adds their WHOOP key and reinstalls.
struct UnconfiguredWhoopSource: WhoopSource {
    let isSample = false
    let isConfigured = false

    func isSignedIn() async -> Bool { false }
    func makeSignInRequest() -> WhoopSignInRequest? { nil }
    func completeSignIn(_ request: WhoopSignInRequest?, callback: URL?) async throws {
        throw WhoopError.notSignedIn
    }
    func signOut() async throws {}
    func loadDays() async throws -> [DaySummary] { throw WhoopError.notSignedIn }
}
