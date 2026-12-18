import AuthenticationServices
import Foundation

/// What the app should do about something going wrong with WHOOP. Kept out
/// of the screens so the wording and the decisions can be tested.
public enum WhoopProblem: Equatable, Sendable {
    /// Nothing to show: the owner backed out, or the request was cancelled.
    case none
    /// WHOOP no longer accepts the saved sign-in.
    case reconnectRequired
    /// There is no saved sign-in at all.
    case signedOut
    /// Something to tell the owner, in a sentence.
    case message(String)

    /// For a failed fetch of the owner's days. Saved numbers stay on screen.
    public static func whenRefreshing(
        _ error: any Error,
        formatTime: (Date) -> String = { $0.formatted(date: .omitted, time: .shortened) }
    ) -> WhoopProblem {
        if isCancellation(error) { return .none }

        if let error = error as? WhoopError {
            switch error {
            case .reconnectRequired:
                return .reconnectRequired
            case .notSignedIn:
                return .signedOut
            case .rateLimited(let retryAt):
                return .message("WHOOP asked for a short pause. Try again after \(formatTime(retryAt)).")
            case .keychain:
                return .message("Couldn't read your saved WHOOP sign-in. Try again, or reconnect WHOOP in Settings.")
            case .serverStatus, .unreadableResponse, .signInDenied, .signInStateMismatch, .signInCallbackMalformed:
                return .message("WHOOP sent back something unexpected. Showing your last saved numbers.")
            }
        }

        return .message("Couldn't reach WHOOP. Showing your last saved numbers.")
    }

    /// For a failed sign-in. Only `.none` and `.message` come back.
    public static func whenSigningIn(_ error: any Error) -> WhoopProblem {
        if isCancellation(error) { return .none }
        if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
            return .none
        }

        if let error = error as? WhoopError {
            switch error {
            case .signInDenied:
                return .message("WHOOP sign-in was declined, so nothing was connected.")
            case .signInStateMismatch, .signInCallbackMalformed:
                return .message("WHOOP's reply didn't match this sign-in attempt. Please try again.")
            case .keychain:
                return .message("Signed in, but the sign-in couldn't be saved on this phone. Please try again.")
            case .serverStatus, .unreadableResponse, .reconnectRequired, .notSignedIn:
                return .message("WHOOP didn't accept the sign-in. Check the WHOOP key in Config/Secrets.xcconfig and the redirect URL in the WHOOP developer dashboard, then try again.")
            case .rateLimited:
                return .message("WHOOP asked for a short pause. Please try again in a minute.")
            }
        }

        if error is URLError {
            return .message("Couldn't reach WHOOP. Check your connection and try again.")
        }
        return .message("Sign-in didn't finish. Please try again.")
    }

    private static func isCancellation(_ error: any Error) -> Bool {
        if error is CancellationError { return true }
        if let error = error as? URLError, error.code == .cancelled { return true }
        return false
    }
}
