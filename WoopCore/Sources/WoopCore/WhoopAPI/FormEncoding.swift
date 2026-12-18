import Foundation

extension [String: String] {
    /// The fields as a URL query or a form body. `URLComponents` leaves "+"
    /// alone and servers read it as a space, so everything outside RFC 3986's
    /// unreserved characters is escaped here instead.
    var formEncoded: String {
        map { "\(escaped($0.key))=\(escaped($0.value))" }.joined(separator: "&")
    }
}

extension URL {
    func withQuery(_ fields: [String: String]) -> URL {
        var components = URLComponents(url: self, resolvingAgainstBaseURL: false)!
        components.percentEncodedQuery = fields.formEncoded
        return components.url!
    }
}

private func escaped(_ text: String) -> String {
    let unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )
    return text.addingPercentEncoding(withAllowedCharacters: unreserved)!
}
