import Foundation
import Security

/// Stores the Groq API key in the Keychain (`com.ilgrillo.app` / account `groqApiKey`).
enum GroqAPIKeyStore {
    private static let service = "com.ilgrillo.app"
    private static let account = "groqApiKey"

    static func setKey(_ key: String) {
        let data = Data(key.utf8)
        SecItemDelete(baseQuery as CFDictionary)

        var query = baseQuery
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked

        SecItemAdd(query as CFDictionary, nil)
    }

    static func getKey() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess, let data = result as? Data,
              let string = String(data: data, encoding: .utf8), !string.isEmpty else {
            return nil
        }
        return string
    }

    static func deleteKey() {
        SecItemDelete(baseQuery as CFDictionary)
    }

    static func hasKey() -> Bool {
        getKey() != nil
    }

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}
