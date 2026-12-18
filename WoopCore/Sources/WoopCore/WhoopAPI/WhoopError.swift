import Foundation

/// What can go wrong with WHOOP. Connection failures are not wrapped: they
/// arrive as `URLError`. So does cancelling a request that is under way, as
/// `URLError.cancelled`; elsewhere cancellation is a `CancellationError`.
public enum WhoopError: Error, Equatable, Sendable {
    /// The owner pressed "deny" on WHOOP's sign-in page.
    case signInDenied
    /// The callback does not belong to this sign-in attempt.
    case signInStateMismatch
    /// The callback belongs to this attempt but carries no authorization code.
    case signInCallbackMalformed

    /// Nobody has signed in, or they signed out.
    case notSignedIn
    /// WHOOP no longer accepts the saved sign-in. Only signing in again helps.
    case reconnectRequired
    /// WHOOP asked for a pause. Nothing is sent before `retryAt`.
    case rateLimited(retryAt: Date)
    /// Any other answer that was not a success.
    case serverStatus(Int)
    /// WHOOP answered, but not with what its documentation describes.
    case unreadableResponse

    /// The Keychain refused to read, save or delete the tokens.
    case keychain(OSStatus)
}
