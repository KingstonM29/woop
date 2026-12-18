import Foundation

/// The owner's WHOOP developer app, as filled in through the build settings.
public struct WhoopConfiguration: Sendable {
    public let clientID: String
    public let clientSecret: String
    public let redirectScheme: String

    /// Reads the three values from the app's Info.plist. Returns nil when any
    /// is missing or blank, which is what an unfilled `Secrets.xcconfig` gives.
    public init?(infoDictionary: [String: Any]) {
        func value(_ key: String) -> String? {
            let text = (infoDictionary[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return text?.isEmpty == false ? text : nil
        }
        guard let clientID = value("WhoopClientID"),
              let clientSecret = value("WhoopClientSecret"),
              let redirectScheme = value("WhoopRedirectScheme")
        else { return nil }
        self.clientID = clientID
        self.clientSecret = clientSecret
        self.redirectScheme = redirectScheme
    }

    var redirectURI: String { "\(redirectScheme)://\(WhoopEndpoints.redirectHostAndPath)" }
}
