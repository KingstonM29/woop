import Foundation
@testable import WoopCore

/// Stands in for WHOOP's servers. Like the real ones it accepts only the
/// newest access token and lets each refresh token be used once. It starts out
/// knowing `WhoopTokens.saved` and hands out access-2 and refresh-2 next, then
/// access-3 and so on.
actor FakeWhoop: WhoopTransport {
    struct Reply: Sendable {
        var status = 200
        var headers: [String: String] = [:]
        var body = ""
    }

    /// Runs before the normal answer. It may wait, throw, or return a reply to
    /// use instead; nil means answer normally.
    typealias Script = @Sendable (URLRequest) async throws -> Reply?

    private(set) var requests: [URLRequest] = []
    private var script: Script
    private var accessRevoked: Bool
    private var generation = 1
    private var waiters: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []

    init(accessRevoked: Bool = false, script: @escaping Script = { _ in nil }) {
        self.accessRevoked = accessRevoked
        self.script = script
    }

    func follow(_ script: @escaping Script) {
        self.script = script
    }

    func waitForRequests(_ count: Int) async {
        guard requests.count < count else { return }
        await withCheckedContinuation { waiters.append((count, $0)) }
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        for waiter in waiters where waiter.count <= requests.count { waiter.continuation.resume() }
        waiters.removeAll { $0.count <= requests.count }

        let scripted = try await script(request)
        // URLSession abandons a request whose task was cancelled.
        try Task.checkCancellation()
        let reply = scripted ?? normalReply(to: request)
        let response = HTTPURLResponse(
            url: request.url!, statusCode: reply.status, httpVersion: nil, headerFields: reply.headers
        )!
        return (Data(reply.body.utf8), response)
    }

    private func normalReply(to request: URLRequest) -> Reply {
        if request.isTokenRequest {
            let form = request.form
            let isValid = form["grant_type"] == "authorization_code" || form["refresh_token"] == "refresh-\(generation)"
            guard isValid else { return Reply(status: 400) }
            generation += 1
            accessRevoked = false
            return .tokens(generation)
        }
        guard !accessRevoked, request.accessToken == "access-\(generation)" else { return Reply(status: 401) }
        return Reply(status: request.httpMethod == "DELETE" ? 204 : 200, body: "made-up data")
    }
}

extension FakeWhoop.Reply {
    static func tokens(_ generation: Int) -> Self {
        Self(body: """
            {"access_token": "access-\(generation)", "refresh_token": "refresh-\(generation)",
             "expires_in": 3600, "scope": "offline", "token_type": "bearer"}
            """)
    }
}

extension URLRequest {
    var isTokenRequest: Bool { url == WhoopEndpoints.tokenURL }
    var form: [String: String] { formFields(httpBody.map { String(decoding: $0, as: UTF8.self) }) }
    var query: [String: String] { formFields(url?.query(percentEncoded: true)) }
    var accessToken: String? {
        value(forHTTPHeaderField: "Authorization").map { String($0.trimmingPrefix("Bearer ")) }
    }
}
