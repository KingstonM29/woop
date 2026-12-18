import Foundation
import Testing
@testable import WoopCore

@Suite struct WhoopSignInRequestTests {
    private let request = WhoopSignInRequest(configuration: .example, state: "abcd1234")

    @Test func authorizationURLCarriesWhatWhoopAsksFor() {
        let url = request.authorizationURL
        #expect(url.absoluteString.hasPrefix("https://api.prod.whoop.com/oauth/oauth2/auth?"))
        #expect(formFields(url.query(percentEncoded: true)) == [
            "response_type": "code",
            "client_id": "client+id",
            "redirect_uri": "woop://oauth/callback",
            "scope": "read:recovery read:cycles read:sleep offline",
            "state": "abcd1234",
        ])
        #expect(request.callbackScheme == "woop")
    }

    @Test func everyAttemptHasItsOwnEightCharacterState() throws {
        let states = try (0..<20).map { _ in
            let url = WhoopSignInRequest(configuration: .example).authorizationURL
            return try #require(formFields(url.query(percentEncoded: true))["state"])
        }
        #expect(states.allSatisfy { $0.count == 8 })
        #expect(Set(states).count == states.count)
    }

    @Test func returnsTheCodeFromItsOwnCallback() throws {
        let callback = URL(string: "woop://oauth/callback?code=made%2Bup&state=abcd1234")!
        #expect(try request.authorizationCode(from: callback) == "made+up")
    }

    @Test(arguments: [
        ("error=access_denied&state=abcd1234", WhoopError.signInDenied),
        ("code=made-up&state=zzzz9999", .signInStateMismatch),
        ("code=made-up", .signInStateMismatch),
        ("state=abcd1234", .signInCallbackMalformed),
        ("code=&state=abcd1234", .signInCallbackMalformed),
        ("error=server_error&state=abcd1234", .signInCallbackMalformed),
    ])
    func rejectsACallbackWithoutAUsableCode(query: String, expected: WhoopError) {
        let callback = URL(string: "woop://oauth/callback?\(query)")!
        #expect(throws: expected) { try request.authorizationCode(from: callback) }
    }
}
