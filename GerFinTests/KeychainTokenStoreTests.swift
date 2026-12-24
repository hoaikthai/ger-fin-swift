import Foundation
import Security
import Testing

@testable import GerFin

struct KeychainTokenStoreTests {
    @Test func roundTripsAndOverwrites() throws {
        let store = KeychainTokenStore(service: "com.gerfin.app.swift.tests.\(UUID().uuidString)")
        defer { store.delete() }

        #expect(store.read() == nil)
        let first = TokenPair(accessToken: "a1", refreshToken: "r1", accessExpiresAt: Date(timeIntervalSince1970: 1_800_000_000))
        try store.save(first)
        #expect(store.read() == first)
        let second = TokenPair(accessToken: "a2", refreshToken: "r2")
        try store.save(second)
        #expect(store.read() == second)
        store.delete()
        #expect(store.read() == nil)
    }

    @Test func readsLegacyPlainAccessToken() throws {
        let service = "com.gerfin.app.swift.tests.\(UUID().uuidString)"
        let store = KeychainTokenStore(service: service)
        defer { store.delete() }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "access_token",
            kSecValueData as String: Data("legacy-token".utf8),
        ]
        #expect(SecItemAdd(query as CFDictionary, nil) == errSecSuccess)

        #expect(store.read() == TokenPair(accessToken: "legacy-token"))
    }
}
