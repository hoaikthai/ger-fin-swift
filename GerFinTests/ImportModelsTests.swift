import Foundation
import Testing

@testable import GerFin

struct ImportModelsTests {
    static let contractSample = #"""
        {
          "previewToken": "abc123",
          "summary": {"rowsToImport": 3, "skipped": 1, "invalid": 1, "duplicates": 1, "firstDate": "2017-08-11", "lastDate": "2026-12-27",
                      "totals": [{"currency": "VND", "income": 1500000, "expense": -250000.5}]},
          "wallets": [
            {"name": "Cash", "currency": "VND", "rowCount": 2, "net": 1250000, "defaultChoice": {"merge": "acc-1"}, "choice": {"merge": "acc-1"}, "warnings": []},
            {"name": "Trip", "currency": "THB", "rowCount": 1, "net": -10.25, "defaultChoice": {"create": {}}, "choice": {"merge": "wallet:Cash"}, "warnings": ["walletCurrencyMismatch"]},
            {"name": "Old", "currency": "USD", "rowCount": 0, "net": 0, "defaultChoice": {"create": {}}, "choice": {"skip": {}}, "warnings": []}
          ],
          "categories": [
            {"name": "Food", "type": "expense", "rowCount": 2, "matchId": "cat-food", "suggestedParentId": null, "defaultChoice": {"existing": "cat-food"}, "choice": {"existing": "cat-food"}},
            {"name": "Snacks", "type": "expense", "rowCount": 1, "matchId": null, "suggestedParentId": "cat-food", "defaultChoice": {"create": {"parentId": "cat-food"}}, "choice": {"create": {"parentId": null}}}
          ],
          "events": [{"name": "Trip", "rowCount": 1, "eventId": null}, {"name": "Tet", "rowCount": 2, "eventId": "ev-1"}],
          "transfers": {"sameCurrencyPairs": 2, "fees": 1,
                        "crossCurrencyPairs": [{"out": {"sourceId": "10", "date": "2024-01-02", "amount": -100, "currency": "USD", "wallet": "Bank", "category": "Transfer", "note": "out"},
                                                "in": {"sourceId": "11", "date": "2024-01-02", "amount": 2500000, "currency": "VND", "wallet": "Cash", "category": "Transfer", "note": ""},
                                                "impliedRate": 25000}],
                        "unpairedLegs": [{"row": {"sourceId": "12", "date": "2024-01-03", "amount": 50, "currency": "VND", "wallet": "Cash", "category": "Transfer", "note": "n"}, "reason": "noMatch", "choice": "import"},
                                         {"row": {"sourceId": "13", "date": "2024-01-04", "amount": -5, "currency": "VND", "wallet": "Cash", "category": "Transfer", "note": ""}, "reason": "sameAccount", "choice": "skip"}]},
          "duplicates": [
            {"row": {"sourceId": "20", "date": "2024-02-01", "amount": -30000, "currency": "VND", "wallet": "Cash", "category": "Food", "note": "pho"},
             "pairRow": null, "existingId": "t-1", "existing": {"date": "2024-02-01", "amount": -30000, "description": "Pho"}, "choice": "keepExisting"},
            {"row": {"sourceId": "21", "date": "2024-02-02", "amount": -10, "currency": "VND", "wallet": "Cash", "category": "Transfer", "note": ""},
             "pairRow": {"sourceId": "22", "date": "2024-02-02", "amount": 10, "currency": "VND", "wallet": "Bank", "category": "Transfer", "note": ""},
             "existingId": "t-2", "existing": {"date": "2024-02-02", "amount": -10, "description": "Move"}, "choice": "addSeparate"}
          ],
          "invalidRows": [{"sourceId": "30", "reason": "badDate"}],
          "warnings": [
            {"code": "noRate", "sourceId": null, "wallet": null, "currency": "THB"},
            {"code": "amountRounded", "sourceId": "5", "wallet": null, "currency": null},
            {"code": "walletCurrencyMismatch", "sourceId": null, "wallet": "Trip", "currency": null}
          ]
        }
        """#

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONCoding.decoder.decode(type, from: Data(json.utf8))
    }

    private func encodedString<T: Encodable>(_ value: T) throws -> String {
        try #require(String(data: ImportDecisions.encoder.encode(value), encoding: .utf8))
    }

    @Test func decodesContractSample() throws {
        let preview = try decode(ImportPreview.self, Self.contractSample)

        #expect(preview.previewToken == "abc123")
        #expect(
            preview.summary
                == ImportPreview.Summary(
                    rowsToImport: 3, skipped: 1, invalid: 1, duplicates: 1, firstDate: "2017-08-11", lastDate: "2026-12-27",
                    totals: [ImportPreview.CurrencyTotal(currency: "VND", income: 1_500_000, expense: Decimal(string: "-250000.5")!)]))
        #expect(preview.wallets.map(\.choice) == [.merge(accountId: "acc-1"), .mergeWallet(name: "Cash"), .skip])
        #expect(preview.wallets.map(\.defaultChoice) == [.merge(accountId: "acc-1"), .create, .create])
        #expect(preview.wallets[1].warnings == [.known(.walletCurrencyMismatch)])
        #expect(preview.wallets[1].net == Decimal(string: "-10.25")!)
        #expect(preview.wallets[1].rowCount == 1)
        #expect(preview.wallets[1].currency == "THB")
        #expect(
            preview.categories[0]
                == ImportPreview.CategoryEntry(
                    name: "Food", type: .expense, rowCount: 2, matchId: "cat-food", suggestedParentId: nil,
                    defaultChoice: .existing("cat-food"), choice: .existing("cat-food")))
        #expect(preview.categories[1].suggestedParentId == "cat-food")
        #expect(preview.categories[1].defaultChoice == .create(parentId: "cat-food"))
        #expect(preview.categories[1].choice == .create(parentId: nil))
        #expect(
            preview.events == [
                ImportPreview.EventEntry(name: "Trip", rowCount: 1, eventId: nil),
                ImportPreview.EventEntry(name: "Tet", rowCount: 2, eventId: "ev-1"),
            ])
        #expect(preview.transfers.sameCurrencyPairs == 2)
        #expect(preview.transfers.fees == 1)
        let cross = try #require(preview.transfers.crossCurrencyPairs.first)
        #expect(
            cross.out
                == RowSummary(
                    sourceId: "10", date: "2024-01-02", amount: -100, currency: "USD", wallet: "Bank", category: "Transfer", note: "out"))
        #expect(cross.in.amount == 2_500_000)
        #expect(cross.impliedRate == 25000)
        #expect(preview.transfers.unpairedLegs.map(\.reason) == [.known(.noMatch), .known(.sameAccount)])
        #expect(preview.transfers.unpairedLegs.map(\.choice) == [.import, .skip])
        #expect(preview.transfers.unpairedLegs[0].row.note == "n")
        #expect(preview.duplicates[0].pairRow == nil)
        #expect(preview.duplicates[0].existing == ImportPreview.ExistingSummary(date: "2024-02-01", amount: -30000, description: "Pho"))
        #expect(preview.duplicates[0].existingId == "t-1")
        #expect(preview.duplicates.map(\.choice) == [.keepExisting, .addSeparate])
        #expect(preview.duplicates[1].pairRow?.sourceId == "22")
        #expect(preview.invalidRows == [ImportPreview.InvalidEntry(sourceId: "30", reason: .known(.badDate))])
        #expect(
            preview.warnings == [
                ImportPreview.Warning(code: .known(.noRate), sourceId: nil, wallet: nil, currency: "THB"),
                ImportPreview.Warning(code: .known(.amountRounded), sourceId: "5", wallet: nil, currency: nil),
                ImportPreview.Warning(code: .known(.walletCurrencyMismatch), sourceId: nil, wallet: "Trip", currency: nil),
            ])
    }

    @Test func decodesNullDatesOfAnEmptyFile() throws {
        let json = #"{"rowsToImport":0,"skipped":0,"invalid":0,"duplicates":0,"firstDate":null,"lastDate":null,"totals":[]}"#
        let summary = try decode(ImportPreview.Summary.self, json)
        #expect(summary.firstDate == nil)
        #expect(summary.lastDate == nil)
    }

    @Test func encodesDecisionsAsContract() throws {
        let decisions = ImportDecisions(
            wallets: ["Cash": .mergeWallet(name: "Cash"), "Bank": .merge(accountId: "acc-1"), "Trip": .create, "Old": .skip],
            categories: ["Snacks": .create(parentId: nil), "Tea": .create(parentId: "cat-1"), "Food": .existing("cat-food")],
            duplicates: Exceptions(defaultChoice: .addSeparate, exceptions: ["20": .keepExisting]),
            unpairedLegs: Exceptions(exceptions: ["12": .skip]))

        #expect(
            try encodedString(decisions)
                == #"{"categories":{"Food":{"existing":"cat-food"},"Snacks":{"create":{"parentId":null}},"Tea":{"create":{"parentId":"cat-1"}}},"#
                + #""duplicates":{"default":"addSeparate","exceptions":{"20":"keepExisting"}},"unpairedLegs":{"exceptions":{"12":"skip"}},"#
                + #""wallets":{"Bank":{"merge":"acc-1"},"Cash":{"merge":"wallet:Cash"},"Old":{"skip":{}},"Trip":{"create":{}}}}"#)
    }

    @Test func emptyDecisionsEncodeAsContract() throws {
        #expect(
            try encodedString(ImportDecisions())
                == #"{"categories":{},"duplicates":{"exceptions":{}},"unpairedLegs":{"exceptions":{}},"wallets":{}}"#)
    }

    @Test func decisionsRoundTrip() throws {
        let decisions = ImportDecisions(
            wallets: ["Cash": .mergeWallet(name: "Bank"), "Bank": .create],
            categories: ["Snacks": .create(parentId: nil)],
            duplicates: Exceptions(defaultChoice: .keepExisting, exceptions: ["1": .addSeparate]),
            unpairedLegs: Exceptions(defaultChoice: .import))
        let data = try ImportDecisions.encoder.encode(decisions)
        #expect(try JSONCoding.decoder.decode(ImportDecisions.self, from: data) == decisions)
    }

    @Test(arguments: [
        #"{"create":{}}"#, #"{"merge":"acc-1"}"#, #"{"merge":"wallet:Cash"}"#, #"{"skip":{}}"#,
    ])
    func walletChoiceRoundTrips(json: String) throws {
        let choice = try decode(WalletChoice.self, json)
        #expect(try encodedString(choice) == json)
    }

    @Test(arguments: [
        #"{"existing":"cat-1"}"#, #"{"create":{"parentId":null}}"#, #"{"create":{"parentId":"cat-1"}}"#,
    ])
    func categoryChoiceRoundTrips(json: String) throws {
        let choice = try decode(CategoryChoice.self, json)
        #expect(try encodedString(choice) == json)
    }

    @Test func malformedChoicesFailToDecode() {
        #expect(throws: DecodingError.self) { try decode(WalletChoice.self, #"{}"#) }
        #expect(throws: DecodingError.self) { try decode(CategoryChoice.self, #"{"other":"x"}"#) }
    }

    @Test func unknownCodesDecode() throws {
        let invalid = try decode(ImportPreview.InvalidEntry.self, #"{"sourceId":"1","reason":"brandNewReason"}"#)
        #expect(invalid.reason == .unknown("brandNewReason"))
        #expect(invalid.reason.rawValue == "brandNewReason")

        let warning = try decode(ImportPreview.Warning.self, #"{"code":"laterWarning","sourceId":null,"wallet":null,"currency":null}"#)
        #expect(warning.code == .unknown("laterWarning"))

        let leg = try decode(
            ImportPreview.UnpairedLeg.self,
            #"{"row":{"sourceId":"1","date":"2024-01-01","amount":1,"currency":"VND","wallet":"W","category":"C","note":""},"reason":"otherReason","choice":"import"}"#
        )
        #expect(leg.reason == .unknown("otherReason"))

        let wallet = try decode(
            ImportPreview.WalletEntry.self,
            #"{"name":"W","currency":"VND","rowCount":1,"net":0,"defaultChoice":{"create":{}},"choice":{"create":{}},"warnings":["newWarning","walletCurrencyMismatch"]}"#
        )
        #expect(wallet.warnings == [.unknown("newWarning"), .known(.walletCurrencyMismatch)])
        #expect(ImportCode<ImportWarningCode>.known(.noRate).rawValue == "noRate")
    }

    @Test func decodesCommitResult() throws {
        let json =
            #"{"accountsCreated":1,"categoriesCreated":2,"eventsCreated":3,"transactionsCreated":40,"transfersCreated":5,"skipped":6}"#
        #expect(
            try decode(ImportResult.self, json)
                == ImportResult(
                    accountsCreated: 1, categoriesCreated: 2, eventsCreated: 3, transactionsCreated: 40, transfersCreated: 5, skipped: 6))
    }
}
