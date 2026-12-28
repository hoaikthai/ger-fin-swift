import Foundation
import Testing

@testable import GerFin

struct ImportListIndexTests {
    static let groupedAmount = String(Formatters.currency(75000, code: "VND").drop { !$0.isNumber })

    static func item(
        _ id: String, date: String, title: String = "t", subtitle: String = "s", amount: Decimal = -1000,
        currency: String = "VND"
    ) -> ImportListItem {
        ImportListItem(id: id, date: date, title: title, subtitle: subtitle, amount: amount, currency: currency)
    }

    @Test func groupsByMonthNewestFirst() {
        let index = ImportListIndex(items: [
            Self.item("b", date: "2026-08-05"),
            Self.item("a", date: "2026-08-05"),
            Self.item("c", date: "2026-09-01"),
            Self.item("d", date: "2026-08-01"),
            Self.item("x", date: ""),
            Self.item("e", date: "2025-12-31"),
        ])
        let sections = index.sections(search: "", only: nil)
        #expect(sections.map(\.month) == ["2026-09", "2026-08", "2025-12", ""])
        #expect(sections[1].items.map(\.id) == ["d", "a", "b"])
        #expect(sections[3].items.map(\.id) == ["x"])
    }

    @Test func searchMatchesNoteCategoryAndAmount() {
        let index = ImportListIndex(items: [
            Self.item("1", date: "2026-08-05", title: "Phở bò", subtitle: "Food", amount: -75000),
            Self.item("2", date: "2026-08-06", title: "", subtitle: "Taxi", amount: -12.5, currency: "USD"),
            Self.item("3", date: "2026-08-07", title: "Rent", subtitle: "Home", amount: -900),
        ])
        func ids(_ text: String) -> [String] { index.sections(search: text, only: nil).flatMap(\.items).map(\.id) }
        #expect(ids("pho") == ["1"])
        #expect(ids("PHỞ") == ["1"])
        #expect(ids("taxi") == ["2"])
        #expect(ids("food") == ["1"])
        #expect(ids(Self.groupedAmount) == ["1"])
        #expect(ids("75000") == ["1"])
        #expect(ids("12.5") == ["2"])
        #expect(ids("  ").count == 3)
        #expect(ids("zzz").isEmpty)
    }

    @Test func searchFoldsVietnameseD() {
        let index = ImportListIndex(items: [
            Self.item("1", date: "2026-08-05", title: "Đà Lạt", subtitle: "Travel"),
            Self.item("2", date: "2026-08-06", title: "Hà Nội", subtitle: "Travel"),
        ])
        #expect(index.sections(search: "da lat", only: nil).flatMap(\.items).map(\.id) == ["1"])
        #expect(index.sections(search: "ĐÀ", only: nil).flatMap(\.items).map(\.id) == ["1"])
        #expect(ImportListIndex.fold("Đà Lạt đi") == "da lat di")
    }

    @Test func onlyFilter() {
        let index = ImportListIndex(items: [
            Self.item("1", date: "2026-08-05", title: "alpha"),
            Self.item("2", date: "2026-08-06", title: "alpha"),
            Self.item("3", date: "2026-09-06", title: "beta"),
        ])
        #expect(index.sections(search: "", only: ["2", "3"]).flatMap(\.items).map(\.id) == ["3", "2"])
        #expect(index.sections(search: "alpha", only: ["2", "3"]).flatMap(\.items).map(\.id) == ["2"])
        #expect(index.sections(search: "", only: []).isEmpty)
    }

    @Test func previewItemsMapRowsAndInvalidEntries() throws {
        let json = Self.previewJSON(duplicates: 2, unpaired: 1, invalid: 2)
        let preview = try JSONCoding.decoder.decode(ImportPreview.self, from: Data(json.utf8))
        let duplicates = preview.duplicateItems()
        #expect(duplicates.count == 2)
        #expect(duplicates[0].id == "d0")
        #expect(duplicates[0].title == "Lunch 0")
        #expect(duplicates[0].subtitle == "Food")
        #expect(duplicates[0].date == "2026-01-01")
        #expect(duplicates[0].currency == "VND")
        let unpaired = preview.unpairedItems()
        #expect(unpaired.map(\.id) == ["u0"])
        #expect(unpaired[0].title == "Transfer")
        let invalid = preview.invalidItems()
        #expect(invalid.map(\.id) == ["i0", "i1"])
        let sections = ImportListIndex(items: invalid).sections(search: "", only: nil)
        #expect(sections.map(\.month) == [""])
    }

    @Test func emptyNoteFallsBackToCategoryTitleAndWalletSubtitle() throws {
        let json = Self.previewJSON(duplicates: 1, unpaired: 0, invalid: 0, note: "")
        let preview = try JSONCoding.decoder.decode(ImportPreview.self, from: Data(json.utf8))
        let item = try #require(preview.duplicateItems().first)
        #expect(item.title == "Food")
        #expect(item.subtitle == "Cash")
    }

    @Test func tenThousandRowsDecodeAndFilter() async throws {
        let json = Self.previewJSON(duplicates: 10_000, unpaired: 0, invalid: 0)
        let clock = ContinuousClock()
        let start = clock.now
        let preview = try await Task.detached {
            try JSONCoding.decoder.decode(ImportPreview.self, from: Data(json.utf8))
        }.value
        let index = ImportListIndex(items: preview.duplicateItems())
        let counts = ["lunch 99", "food", Self.groupedAmount, "pho", "zzz"].map {
            index.sections(search: $0, only: nil).reduce(0) { $0 + $1.items.count }
        }
        let elapsed = clock.now - start
        #expect(counts[0] > 0)
        #expect(counts[1] == 10_000)
        #expect(counts[4] == 0)
        #expect(elapsed < .seconds(3))
    }

    static func row(_ id: String, index: Int, note: String) -> String {
        let day = String(format: "%02d", index % 28 + 1)
        let month = String(format: "%02d", index / 28 % 12 + 1)
        return #"{"sourceId":"\#(id)","date":"2026-\#(month)-\#(day)","amount":-75000,"currency":"VND","#
            + #""wallet":"Cash","category":"Food","note":"\#(note)"}"#
    }

    static func previewJSON(duplicates: Int, unpaired: Int, invalid: Int, note: String? = nil) -> String {
        let duplicateItems = (0..<duplicates).map { index in
            let text = note ?? "Lunch \(index)"
            return #"{"row":\#(row("d\(index)", index: index, note: text)),"pairRow":null,"existingId":"t-\#(index)","#
                + #""existing":{"date":"2026-10-03","amount":-75000,"description":"d"},"choice":"keepExisting"}"#
        }
        let unpairedItems = (0..<unpaired).map { index in
            #"{"row":\#(row("u\(index)", index: index, note: "Transfer")),"reason":"noMatch","choice":"import"}"#
        }
        let invalidItems = (0..<invalid).map { #"{"sourceId":"i\#($0)","reason":"badDate"}"# }
        return #"{"previewToken":"tok","#
            + #""summary":{"rowsToImport":0,"skipped":0,"invalid":\#(invalid),"duplicates":\#(duplicates),"#
            + #""firstDate":null,"lastDate":null,"totals":[]},"wallets":[],"categories":[],"events":[],"#
            + #""transfers":{"sameCurrencyPairs":0,"fees":0,"crossCurrencyPairs":[],"#
            + #""unpairedLegs":[\#(unpairedItems.joined(separator: ","))]},"#
            + #""duplicates":[\#(duplicateItems.joined(separator: ","))],"#
            + #""invalidRows":[\#(invalidItems.joined(separator: ","))],"warnings":[]}"#
    }
}
