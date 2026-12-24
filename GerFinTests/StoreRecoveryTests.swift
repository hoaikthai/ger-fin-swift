import CoreData
import Foundation
import Testing

@testable import GerFin

struct StoreRecoveryTests {
    private struct WrappedError: Error {
        let underlying: (any Error)?
    }

    private static func wrapping(_ error: NSError) -> NSError {
        NSError(domain: "Outer", code: 1, userInfo: [NSUnderlyingErrorKey: error])
    }

    @Test func corruptFileErrorIsCorruption() {
        #expect(StoreRecovery.isCorruption(NSError(domain: NSCocoaErrorDomain, code: NSFileReadCorruptFileError)))
        #expect(StoreRecovery.isCorruption(Self.wrapping(NSError(domain: NSCocoaErrorDomain, code: 259))))
    }

    @Test func sqliteCorruptAndNotADatabaseAreCorruption() {
        #expect(StoreRecovery.isCorruption(Self.wrapping(NSError(domain: "NSSQLiteErrorDomain", code: 11))))
        #expect(StoreRecovery.isCorruption(Self.wrapping(NSError(domain: "NSSQLiteErrorDomain", code: 26))))
    }

    @Test func detailedErrorsAreSearched() {
        let detailed = NSError(
            domain: "Outer", code: 1,
            userInfo: [
                NSDetailedErrorsKey: [NSError(domain: "Other", code: 2), NSError(domain: "NSSQLiteErrorDomain", code: 26)]
            ])
        #expect(StoreRecovery.isCorruption(detailed))
    }

    @Test func swiftErrorWrappingCocoaErrorIsSearched() {
        #expect(StoreRecovery.isCorruption(WrappedError(underlying: CocoaError(.fileReadCorruptFile))))
        #expect(!StoreRecovery.isCorruption(WrappedError(underlying: nil)))
    }

    @Test func otherErrorsAreNotCorruption() {
        #expect(!StoreRecovery.isCorruption(Self.wrapping(NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoPermissionError))))
        #expect(!StoreRecovery.isCorruption(Self.wrapping(NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM)))))
        #expect(!StoreRecovery.isCorruption(Self.wrapping(NSError(domain: NSCocoaErrorDomain, code: 134110))))
        #expect(!StoreRecovery.isCorruption(Self.wrapping(NSError(domain: "NSSQLiteErrorDomain", code: 5))))
        #expect(!StoreRecovery.isCorruption(WrappedError(underlying: CocoaError(.fileReadNoPermission))))
    }
}
