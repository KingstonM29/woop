import AuthenticationServices
import Foundation
import Testing
@testable import WoopCore

@Suite struct WhoopProblemRefreshTests {
    private func problem(_ error: any Error) -> WhoopProblem {
        WhoopProblem.whenRefreshing(error, formatTime: { _ in "9:41" })
    }

    @Test func aRejectedSignInAsksToReconnect() {
        #expect(problem(WhoopError.reconnectRequired) == .reconnectRequired)
    }

    @Test func noSavedSignInMeansSignedOut() {
        #expect(problem(WhoopError.notSignedIn) == .signedOut)
    }

    @Test func aRateLimitSaysWhenToTryAgain() {
        #expect(problem(WhoopError.rateLimited(retryAt: .now))
            == .message("WHOOP asked for a short pause. Try again after 9:41."))
    }

    @Test func cancelledRequestsShowNothing() {
        #expect(problem(CancellationError()) == .none)
        #expect(problem(URLError(.cancelled)) == .none)
    }

    @Test func beingOfflineKeepsSavedNumbers() {
        #expect(problem(URLError(.notConnectedToInternet))
            == .message("Couldn't reach WHOOP. Showing your last saved numbers."))
    }

    @Test func unexpectedAnswersSaySo() {
        let expected = WhoopProblem.message("WHOOP sent back something unexpected. Showing your last saved numbers.")
        #expect(problem(WhoopError.serverStatus(500)) == expected)
        #expect(problem(WhoopError.unreadableResponse) == expected)
    }

    @Test func aKeychainFailurePointsAtReconnecting() {
        #expect(problem(WhoopError.keychain(-25300))
            == .message("Couldn't read your saved WHOOP sign-in. Try again, or reconnect WHOOP in Settings."))
    }

    @Test func anUnknownErrorIsTreatedAsNotReachingWhoop() {
        struct Odd: Error {}
        #expect(problem(Odd()) == .message("Couldn't reach WHOOP. Showing your last saved numbers."))
    }
}

@Suite struct WhoopProblemSignInTests {
    private func problem(_ error: any Error) -> WhoopProblem {
        WhoopProblem.whenSigningIn(error)
    }

    private func isMessage(_ problem: WhoopProblem, containing text: String) -> Bool {
        if case .message(let message) = problem { return message.contains(text) }
        return false
    }

    @Test func closingTheSignInSheetShowsNothing() {
        #expect(problem(ASWebAuthenticationSessionError(.canceledLogin)) == .none)
        #expect(problem(CancellationError()) == .none)
        #expect(problem(URLError(.cancelled)) == .none)
    }

    @Test func pressingDenySaysNothingWasConnected() {
        #expect(isMessage(problem(WhoopError.signInDenied), containing: "declined"))
    }

    @Test func aMismatchedReplyAsksToTryAgain() {
        #expect(isMessage(problem(WhoopError.signInStateMismatch), containing: "didn't match"))
        #expect(isMessage(problem(WhoopError.signInCallbackMalformed), containing: "didn't match"))
    }

    @Test func aRefusedExchangePointsAtTheKeyAndRedirect() {
        let refused = problem(WhoopError.serverStatus(401))
        #expect(isMessage(refused, containing: "Secrets.xcconfig"))
        #expect(isMessage(refused, containing: "redirect URL"))
    }

    @Test func beingOfflineSaysToCheckTheConnection() {
        #expect(isMessage(problem(URLError(.notConnectedToInternet)), containing: "connection"))
    }

    @Test func aKeychainFailureSaysTheSignInWasNotSaved() {
        #expect(isMessage(problem(WhoopError.keychain(-25300)), containing: "couldn't be saved"))
    }

    @Test func signInNeverAsksToReconnectOrSignOut() {
        // Those two outcomes only make sense for a fetch.
        for error in [WhoopError.reconnectRequired, .notSignedIn] {
            #expect(isMessage(problem(error), containing: "didn't accept"))
        }
    }

    @Test func anUnknownErrorStillGivesAMessage() {
        struct Odd: Error {}
        #expect(isMessage(problem(Odd()), containing: "try again"))
    }
}
