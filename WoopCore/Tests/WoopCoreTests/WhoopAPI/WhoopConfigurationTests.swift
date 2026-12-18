import Testing
@testable import WoopCore

@Suite struct WhoopConfigurationTests {
    private let filledIn = [
        "WhoopClientID": "client-id",
        "WhoopClientSecret": "client-secret",
        "WhoopRedirectScheme": "woop",
    ]

    @Test func readsTheThreeValues() throws {
        let configuration = try #require(WhoopConfiguration(infoDictionary: filledIn))
        #expect(configuration.clientID == "client-id")
        #expect(configuration.clientSecret == "client-secret")
        #expect(configuration.redirectScheme == "woop")
    }

    @Test(arguments: ["WhoopClientID", "WhoopClientSecret", "WhoopRedirectScheme"])
    func isNilWhenAValueIsMissingOrBlank(key: String) {
        for blank in [nil, "", "  "] {
            var dictionary = filledIn
            dictionary[key] = blank
            #expect(WhoopConfiguration(infoDictionary: dictionary) == nil)
        }
    }
}
