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

    /// The Keychain refused to read, save or delete the tokens.
    case keychain(OSStatus)
}
