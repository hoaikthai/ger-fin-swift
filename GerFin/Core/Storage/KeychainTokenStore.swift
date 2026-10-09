import Foundation
import Security

struct KeychainError: Error, Equatable {
    let status: OSStatus
}

struct KeychainTokenStore: TokenStore {
    let service: String
    let account: String

    init(service: String = "com.gerfin.app.swift", account: String = "access_token") {
        self.service = service
        self.account = account
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    func read() -> TokenPair? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        if let pair = try? JSONDecoder().decode(TokenPair.self, from: data) { return pair }
        // Builds before refresh tokens stored the bare access token.
        let legacy = String(decoding: data, as: UTF8.self)
        return legacy.isEmpty ? nil : TokenPair(accessToken: legacy)
    }

    func save(_ tokens: TokenPair) throws {
        delete()
        var query = baseQuery
        query[kSecValueData as String] = try JSONEncoder().encode(tokens)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    func delete() {
        _ = SecItemDelete(baseQuery as CFDictionary)
    }
}
