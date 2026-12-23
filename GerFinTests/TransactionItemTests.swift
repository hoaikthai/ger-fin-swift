import Foundation
import Testing
@testable import GerFin

@MainActor
struct TransactionItemTests {
    @Test func buildsFromDTOWithAccountCurrencyAndTransferFlag() {
        let item = TransactionItem(Fixtures.transaction("t1", account: "acc-2", relatedId: "t9"),
                                   categoryNames: ["cat-1": "Food"], currencies: ["acc-2": "USD"],
                                   fallbackCurrency: "VND", status: .pending)
        #expect(item.currency == "USD")
        #expect(item.categoryName == "Food")
        #expect(item.isTransfer)
        #expect(item.status == .pending)
    }

    @Test func fallsBackToGivenCurrency() {
        let item = TransactionItem(Fixtures.transaction("t1", account: "gone"), categoryNames: [:], currencies: [:],
                                   fallbackCurrency: "VND", status: nil)
        #expect(item.currency == "VND")
        #expect(!item.isTransfer)
    }

    @Test func recurringFlag() {
        var generated = Fixtures.transaction("t1")
        generated.recurringTransactionId = "rec-1"
        func item(_ tx: TransactionDTO) -> TransactionItem {
            TransactionItem(tx, categoryNames: [:], currencies: [:], fallbackCurrency: "VND", status: nil)
        }
        #expect(item(generated).isRecurring)
        #expect(!item(Fixtures.transaction("t2")).isRecurring)
    }
}
