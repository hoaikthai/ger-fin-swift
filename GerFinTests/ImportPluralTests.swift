import Foundation
import Testing

@testable import GerFin

struct ImportPluralTests {
    @Test func countsUseSingularForOne() {
        #expect(String(localized: "import.commit \(1)") == "Import 1 transaction")
        #expect(String(localized: "import.commit \(2)") == "Import 2 transactions")
        #expect(String(localized: "import.result.accounts \(1)") == "1 account created")
        #expect(String(localized: "import.result.categories \(1)") == "1 category created")
        #expect(String(localized: "import.result.events \(1)") == "1 event created")
        #expect(String(localized: "import.result.transactions \(1)") == "1 transaction added")
        #expect(String(localized: "import.result.transfers \(1)") == "1 transfer added")
        #expect(String(localized: "import.result.skipped \(1)") == "1 row skipped")
        #expect(String(localized: "import.result.skipped \(3)") == "3 rows skipped")
        #expect(String(localized: "import.summary.rows \(1)") == "1 row to import")
        #expect(String(localized: "import.summary.rows \(5)") == "5 rows to import")
        #expect(String(localized: "import.transfers.same \(1)") == "1 transfer in the same currency")
        #expect(String(localized: "import.transfers.fees \(1)") == "1 transfer fee")
        #expect(String(localized: "import.transfers.fees \(0)") == "0 transfer fees")
    }
}
