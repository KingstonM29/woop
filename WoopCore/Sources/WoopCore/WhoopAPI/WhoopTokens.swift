import Foundation

public struct WhoopTokens: Codable, Equatable, Sendable {
    public var access: String
    /// Works once. WHOOP hands out a new one with every refresh.
    public var refresh: String
    public var expiresAt: Date

    public init(access: String, refresh: String, expiresAt: Date) {
        self.access = access
        self.refresh = refresh
        self.expiresAt = expiresAt
    }
}

/// Where the one set of tokens is kept between launches.
public protocol WhoopTokenStore: Sendable {
    /// Nil when nothing is saved.
    func load() throws -> WhoopTokens?
    /// Replaces whatever was saved before.
    func save(_ tokens: WhoopTokens) throws
    /// Succeeds when there is nothing to delete.
    func delete() throws
}
