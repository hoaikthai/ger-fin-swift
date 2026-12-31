import CoreData
import Foundation
import SwiftData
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

    @Test func migrationErrorsAreMigrationFailures() {
        #if compiler(>=6.4)
            if #available(iOS 27, *) {
                #expect(StoreRecovery.isMigrationFailure(SwiftDataError.unknownDataStoreSchema))
            }
        #endif
        #expect(StoreRecovery.isMigrationFailure(SwiftDataError.unknownSchema))
        #expect(StoreRecovery.isMigrationFailure(SwiftDataError.backwardMigration))
        #expect(StoreRecovery.isMigrationFailure(Self.wrapping(NSError(domain: NSCocoaErrorDomain, code: 134110))))
        #expect(StoreRecovery.isMigrationFailure(Self.wrapping(NSError(domain: NSCocoaErrorDomain, code: 134504))))
        #expect(StoreRecovery.isMigrationFailure(WrappedError(underlying: CocoaError(.migrationMissingSourceModel))))
    }

    @Test func otherErrorsAreNotMigrationFailures() {
        #expect(!StoreRecovery.isMigrationFailure(SwiftDataError.loadIssueModelContainer))
        #expect(!StoreRecovery.isMigrationFailure(Self.wrapping(NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoPermissionError))))
        #expect(!StoreRecovery.isMigrationFailure(Self.wrapping(NSError(domain: NSCocoaErrorDomain, code: NSFileWriteOutOfSpaceError))))
        #expect(!StoreRecovery.isMigrationFailure(Self.wrapping(NSError(domain: "NSSQLiteErrorDomain", code: 13))))
        #expect(!StoreRecovery.isMigrationFailure(WrappedError(underlying: nil)))
    }
}
