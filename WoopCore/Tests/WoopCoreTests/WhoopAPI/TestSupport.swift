import Foundation
@testable import WoopCore

extension WhoopConfiguration {
    static let example = WhoopConfiguration(infoDictionary: [
        "WhoopClientID": "client+id",
        "WhoopClientSecret": "client&secret",
        "WhoopRedirectScheme": "woop",
    ])!
}

/// Reads a query or form body the way a server does: "+" means a space.
func formFields(_ encoded: String?) -> [String: String] {
    var fields: [String: String] = [:]
    for pair in (encoded ?? "").split(separator: "&") {
        let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            .map { $0.replacing("+", with: " ").removingPercentEncoding! }
        fields[parts[0]] = parts[1]
    }
    return fields
}
