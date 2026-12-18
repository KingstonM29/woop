import Foundation

enum WhoopJSON {
    static func decode<Value: Decodable>(_ type: Value.Type = Value.self, from data: Data) throws -> Value {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            guard let date = date(from: try container.decode(String.self)) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not an RFC 3339 date")
            }
            return date
        }
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw WhoopError.unreadableResponse
        }
    }

    /// WHOOP's dates usually have fractional seconds. `ISO8601DateFormatter`
    /// either requires them or refuses them, so both are tried.
    private static func date(from text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }
}
