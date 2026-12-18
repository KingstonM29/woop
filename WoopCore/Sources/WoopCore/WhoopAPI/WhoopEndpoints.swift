import Foundation

/// Fixed facts about the official WHOOP developer API, taken from
/// https://developer.whoop.com (read 2026-12-18). Confirm against the live
/// docs before relying on a detail that is not exercised by a test.
public enum WhoopEndpoints {
    public static let authorizeURL = URL(string: "https://api.prod.whoop.com/oauth/oauth2/auth")!
    public static let tokenURL = URL(string: "https://api.prod.whoop.com/oauth/oauth2/token")!
    public static let apiBaseURL = URL(string: "https://api.prod.whoop.com/developer")!

    /// Collections accept `limit` (max 25), `start`, `end` and `nextToken`.
    public static let cyclePath = "/v2/cycle"
    public static let recoveryPath = "/v2/recovery"
    public static let sleepPath = "/v2/activity/sleep"
    public static let revokeAccessPath = "/v2/user/access"

    public static let maxPageSize = 25

    /// `offline` is what makes WHOOP hand back a refresh token.
    public static let scopes = ["read:recovery", "read:cycles", "read:sleep", "offline"]

    /// The path the app appends to the redirect scheme from the build
    /// settings, giving for example `woop://oauth/callback`.
    public static let redirectHostAndPath = "oauth/callback"

    /// WHOOP requires the OAuth `state` value to be exactly this long.
    public static let stateLength = 8
}
