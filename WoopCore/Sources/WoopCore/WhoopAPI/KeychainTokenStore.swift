import Foundation
import Security

/// Keeps the tokens in a single Keychain item that stays on this phone.
public struct KeychainTokenStore: WhoopTokenStore {
    private let service: String

    public init(service: String = "woop.whoop-tokens") {
        self.service = service
    }

    private var item: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: "whoop",
        ]
    }

    public func load() throws -> WhoopTokens? {
        var query = item
        query[kSecReturnData] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        try check(status)
        // An item this version cannot read counts as no sign-in; the next
        // sign-in replaces it.
        return (result as? Data).flatMap { try? JSONDecoder().decode(WhoopTokens.self, from: $0) }
    }

    public func save(_ tokens: WhoopTokens) throws {
        let contents: [CFString: Any] = [
            kSecValueData: try JSONEncoder().encode(tokens),
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemUpdate(item as CFDictionary, contents as CFDictionary)
        if status == errSecItemNotFound {
            try check(SecItemAdd(item.merging(contents) { $1 } as CFDictionary, nil))
        } else {
            try check(status)
        }
    }

    public func delete() throws {
        let status = SecItemDelete(item as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }

    private func check(_ status: OSStatus) throws {
        if status != errSecSuccess { throw WhoopError.keychain(status) }
    }
}
