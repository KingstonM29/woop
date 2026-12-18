import Foundation

/// One attempt at signing in. Open `authorizationURL` in the system sign-in
/// sheet, then hand the callback URL to `authorizationCode(from:)`.
public struct WhoopSignInRequest: Sendable {
    public let authorizationURL: URL
    public let callbackScheme: String
    private let state: String

    public init(configuration: WhoopConfiguration) {
        let characters = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
        let state = (0..<WhoopEndpoints.stateLength).map { _ in characters.randomElement()! }
        self.init(configuration: configuration, state: String(state))
    }

    init(configuration: WhoopConfiguration, state: String) {
        self.state = state
        callbackScheme = configuration.redirectScheme
        authorizationURL = WhoopEndpoints.authorizeURL.withQuery([
            "response_type": "code",
            "client_id": configuration.clientID,
            "redirect_uri": configuration.redirectURI,
            "scope": WhoopEndpoints.scopes.joined(separator: " "),
            "state": state,
        ])
    }

    /// Throws `signInStateMismatch`, `signInDenied` or
    /// `signInCallbackMalformed`.
    public func authorizationCode(from callback: URL) throws -> String {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }

        guard value("state") == state else { throw WhoopError.signInStateMismatch }
        if value("error") == "access_denied" { throw WhoopError.signInDenied }
        guard let code = value("code"), !code.isEmpty else { throw WhoopError.signInCallbackMalformed }
        return code
    }
}
