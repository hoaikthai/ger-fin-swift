import Foundation
import Testing
@testable import GerFin

struct KeychainTokenStoreTests {
    @Test func roundTripsAndOverwrites() throws {
        let store = KeychainTokenStore(service: "com.gerfin.app.swift.tests.\(UUID().uuidString)")
        defer { store.delete() }

        #expect(store.read() == nil)
        try store.save("first")
        #expect(store.read() == "first")
        try store.save("second")
        #expect(store.read() == "second")
        store.delete()
        #expect(store.read() == nil)
    }
}
