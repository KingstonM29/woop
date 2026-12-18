import Foundation

/// The signed-in connection to WHOOP, and the only thing that touches the
/// tokens. Create one and share it: two sessions over the same store could
/// both spend the same refresh token.
///
/// The store is the only copy of the tokens. Reading it again after every
/// suspension is how this actor notices a sign-out, a new sign-in or a refresh
/// that happened while it was waiting.
public actor WhoopSession {
    private let configuration: WhoopConfiguration
    private let transport: any WhoopTransport
    private let store: any WhoopTokenStore
    private let now: @Sendable () -> Date

    private var refreshInFlight: (replacing: WhoopTokens, task: Task<WhoopTokens, any Error>)?
    private var pausedUntil = Date.distantPast

    public init(
        configuration: WhoopConfiguration,
        transport: any WhoopTransport = URLSessionTransport(),
        store: any WhoopTokenStore = KeychainTokenStore(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.configuration = configuration
        self.transport = transport
        self.store = store
        self.now = now
    }

    /// True until signing out, even when WHOOP has stopped accepting the
    /// saved sign-in and requests throw `reconnectRequired`.
    public var isSignedIn: Bool {
        get throws { try store.load() != nil }
    }

    /// Trades the code from `WhoopSignInRequest` for tokens and saves them.
    ///
    /// WHOOP does not document the parameters of this exchange. These are the
    /// standard OAuth ones, not yet confirmed against the live service.
    public func signIn(code: String) async throws {
        try store.save(await requestTokens([
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": configuration.redirectURI,
        ]))
    }

    /// Forgets the tokens at once, then asks WHOOP to withdraw the app's
    /// access. If this throws anything but a `keychain` error, the phone is
    /// signed out but WHOOP may still list the app as connected.
    public func signOut() async throws {
        let saved = Result { try store.load() }
        try store.delete()
        guard var tokens = try saved.get() else { return }

        if needsRefresh(tokens) { tokens = try await refreshed(tokens) }
        var request = URLRequest(url: WhoopEndpoints.apiBaseURL.appending(path: WhoopEndpoints.revokeAccessPath))
        request.httpMethod = "DELETE"
        _ = try await send(request, as: tokens, afterRejection: { try await self.refreshed($0) })
    }

    func get(_ path: String, query: [String: String]) async throws -> Data {
        let url = WhoopEndpoints.apiBaseURL.appending(path: path).withQuery(query)
        return try await send(
            URLRequest(url: url),
            as: usableTokens(),
            afterRejection: { try await self.usableTokens(rejected: $0) }
        )
    }

    // MARK: - Tokens

    /// The saved tokens, refreshed first if they are out of date or are the
    /// ones WHOOP just `rejected`.
    private func usableTokens(rejected: WhoopTokens? = nil) async throws -> WhoopTokens {
        if let saved = try store.load(), saved == rejected || needsRefresh(saved) {
            do {
                _ = try await refreshed(saved)
            } catch {
                // After a sign-out or a new sign-in these tokens no longer matter.
                if try store.load() == saved { throw error }
            }
        }
        guard let tokens = try store.load() else { throw WhoopError.notSignedIn }
        return tokens
    }

    /// Starting a refresh makes WHOOP reject the old access token, so tokens
    /// being refreshed are as good as expired.
    private func needsRefresh(_ tokens: WhoopTokens) -> Bool {
        tokens.expiresAt <= now() || refreshInFlight?.replacing == tokens
    }

    /// The replacement for `tokens`, from the refresh already running if there
    /// is one. The refresh has its own task because a cancelled caller must not
    /// take it down: the new refresh token would be lost and the old one is
    /// already spent.
    private func refreshed(_ tokens: WhoopTokens) async throws -> WhoopTokens {
        if let refreshInFlight, refreshInFlight.replacing == tokens {
            return try await refreshInFlight.task.value
        }
        let task = Task {
            defer {
                if refreshInFlight?.replacing == tokens { refreshInFlight = nil }
            }
            let replacement = try await requestReplacement(for: tokens)
            // Anything else in the store means a sign-out or a new sign-in won.
            if try store.load() == tokens { try store.save(replacement) }
            return replacement
        }
        refreshInFlight = (tokens, task)
        return try await task.value
    }

    private func requestReplacement(for tokens: WhoopTokens) async throws -> WhoopTokens {
        do {
            return try await requestTokens([
                "grant_type": "refresh_token",
                "refresh_token": tokens.refresh,
                "scope": "offline",
            ])
        } catch WhoopError.serverStatus(400), WhoopError.serverStatus(401) {
            throw WhoopError.reconnectRequired
        }
    }

    private func requestTokens(_ grant: [String: String]) async throws -> WhoopTokens {
        struct Reply: Decodable {
            var accessToken: String
            var refreshToken: String
            var expiresIn: TimeInterval
        }

        var fields = grant
        fields["client_id"] = configuration.clientID
        fields["client_secret"] = configuration.clientSecret

        var request = URLRequest(url: WhoopEndpoints.tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(fields.formEncoded.utf8)

        let (data, status) = try await send(request)
        guard 200..<300 ~= status else { throw WhoopError.serverStatus(status) }
        let reply = try WhoopJSON.decode(Reply.self, from: data)
        return WhoopTokens(
            access: reply.accessToken,
            refresh: reply.refreshToken,
            expiresAt: now().addingTimeInterval(reply.expiresIn)
        )
    }

    // MARK: - Requests

    /// Sends `request` with the access token. If WHOOP rejects it, tries once
    /// more with the tokens `afterRejection` supplies.
    private func send(
        _ request: URLRequest,
        as tokens: WhoopTokens,
        afterRejection: @Sendable (WhoopTokens) async throws -> WhoopTokens
    ) async throws -> Data {
        var (data, status) = try await send(request.authorized(by: tokens))
        if status == 401 {
            let replacement = try await afterRejection(tokens)
            (data, status) = try await send(request.authorized(by: replacement))
            if status == 401 { throw WhoopError.reconnectRequired }
        }
        guard 200..<300 ~= status else { throw WhoopError.serverStatus(status) }
        return data
    }

    /// Every request leaves through here, so one 429 pauses them all.
    private func send(_ request: URLRequest) async throws -> (data: Data, status: Int) {
        guard now() >= pausedUntil else { throw WhoopError.rateLimited(retryAt: pausedUntil) }
        let (data, response) = try await transport.send(request)
        if response.statusCode == 429 {
            let reset = response.value(forHTTPHeaderField: "X-RateLimit-Reset").flatMap(Int.init) ?? 0
            pausedUntil = max(pausedUntil, now().addingTimeInterval(TimeInterval(max(60, reset))))
            throw WhoopError.rateLimited(retryAt: pausedUntil)
        }
        return (data, response.statusCode)
    }
}

extension URLRequest {
    fileprivate func authorized(by tokens: WhoopTokens) -> URLRequest {
        var request = self
        request.setValue("Bearer \(tokens.access)", forHTTPHeaderField: "Authorization")
        return request
    }
}
