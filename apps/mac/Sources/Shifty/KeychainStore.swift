import Foundation
import Security

/// The OpenAI API key. Keychain is the only place it is ever stored.
enum KeychainStore {
    private static var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "shifty-openai", kSecAttrAccount: "shifty"]
    }

    static func load() -> String? {
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query.merging([kSecReturnData: true]) { $1 } as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Checks for a key without reading it.
    static var hasKey: Bool { SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess }

    static func save(_ key: String) -> Bool {
        let value = [kSecValueData: Data(key.utf8)] as CFDictionary
        let status = SecItemUpdate(query as CFDictionary, value)
        guard status == errSecItemNotFound else { return status == errSecSuccess }
        return SecItemAdd(query.merging([kSecValueData: Data(key.utf8)]) { $1 } as CFDictionary, nil) == errSecSuccess
    }

    static func delete() -> Bool {
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
