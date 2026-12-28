import Foundation

struct RowSummary: Codable, Hashable, Sendable, Identifiable {
    var sourceId: String
    var date: String
    var amount: Decimal
    var currency: String
    var wallet: String
    var category: String
    var note: String

    var id: String { sourceId }
}

struct ImportPreview: Codable, Equatable, Sendable {
    struct Summary: Codable, Equatable, Sendable {
        var rowsToImport: Int
        var skipped: Int
        var invalid: Int
        var duplicates: Int
        var firstDate: String?
        var lastDate: String?
        var totals: [CurrencyTotal]
    }

    struct CurrencyTotal: Codable, Hashable, Sendable {
        var currency: String
        var income: Decimal
        var expense: Decimal
    }

    struct WalletEntry: Codable, Hashable, Sendable, Identifiable {
        var name: String
        var currency: String
        var rowCount: Int
        var net: Decimal
        var defaultChoice: WalletChoice
        var choice: WalletChoice
        var warnings: [ImportCode<ImportWarningCode>]

        var id: String { name }
    }

    struct CategoryEntry: Codable, Hashable, Sendable, Identifiable {
        var name: String
        var type: TransactionType
        var rowCount: Int
        var matchId: String?
        var suggestedParentId: String?
        var defaultChoice: CategoryChoice
        var choice: CategoryChoice

        var id: String { name }
    }

    struct EventEntry: Codable, Hashable, Sendable, Identifiable {
        var name: String
        var rowCount: Int
        var eventId: String?

        var id: String { name }
    }

    struct Transfers: Codable, Equatable, Sendable {
        var sameCurrencyPairs: Int
        var fees: Int
        var crossCurrencyPairs: [CrossCurrencyPair]
        var unpairedLegs: [UnpairedLeg]
    }

    struct CrossCurrencyPair: Codable, Hashable, Sendable, Identifiable {
        var out: RowSummary
        var `in`: RowSummary
        var impliedRate: Double

        var id: String { out.sourceId }
    }

    struct UnpairedLeg: Codable, Hashable, Sendable, Identifiable {
        var row: RowSummary
        var reason: ImportCode<UnpairedLegReason>
        var choice: UnpairedChoice

        var id: String { row.sourceId }
    }

    struct DuplicateEntry: Codable, Hashable, Sendable, Identifiable {
        var row: RowSummary
        var pairRow: RowSummary?
        var existingId: String
        var existing: ExistingSummary
        var choice: DuplicateChoice

        var id: String { row.sourceId }
    }

    struct ExistingSummary: Codable, Hashable, Sendable {
        var date: String
        var amount: Decimal
        var description: String
    }

    struct InvalidEntry: Codable, Hashable, Sendable, Identifiable {
        var sourceId: String
        var reason: ImportCode<InvalidRowReason>

        var id: String { sourceId }
    }

    struct Warning: Codable, Hashable, Sendable {
        var code: ImportCode<ImportWarningCode>
        var sourceId: String?
        var wallet: String?
        var currency: String?
    }

    var previewToken: String
    var summary: Summary
    var wallets: [WalletEntry]
    var categories: [CategoryEntry]
    var events: [EventEntry]
    var transfers: Transfers
    var duplicates: [DuplicateEntry]
    var invalidRows: [InvalidEntry]
    var warnings: [Warning]
}
