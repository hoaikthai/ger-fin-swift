import Foundation
import Synchronization
import Testing

@testable import GerFin

@MainActor
struct ImportFlowModelTests {
    static let url = URL(fileURLWithPath: "/tmp/export.xlsx")
    static let previewKey = "POST imports/moneylover/preview"
    static let commitKey = "POST imports/moneylover/commit"
    static let staleMessage = "Your data changed since the preview. Preview again."
    static let runningMessage = "An import is already running"
    static let resultJSON =
        #"{"accountsCreated":1,"categoriesCreated":2,"eventsCreated":0,"transactionsCreated":10,"transfersCreated":1,"skipped":0}"#

    struct Duplicate {
        var id: String
        var pair = false
        var choice: DuplicateChoice = .keepExisting
    }

    struct Unpaired {
        var id: String
        var choice: UnpairedChoice = .import
    }

    struct FailingReader: ImportFileReading {
        func read(_ url: URL) async throws -> Data { throw CocoaError(.fileReadNoPermission) }
    }

    struct TooLargeReader: ImportFileReading {
        func read(_ url: URL) async throws -> Data { throw ImportFileError.tooLarge }
    }

    final class Gate: Sendable {
        private let state = Mutex<(arrived: Bool, released: Bool)>((false, false))
        func arrive() async {
            state.withLock { $0.arrived = true }
            while !state.withLock({ $0.released }) { try? await Task.sleep(for: .milliseconds(5)) }
        }
        func waitUntilArrived() async {
            for _ in 0..<400 where !state.withLock({ $0.arrived }) { try? await Task.sleep(for: .milliseconds(5)) }
        }
        func release() { state.withLock { $0.released = true } }
    }

    final class SyncCounter {
        var count = 0
    }

    let api = StubAPIClient(replies: [:])
    let sync = SyncCounter()

    static func row(_ id: String) -> String {
        #"{"sourceId":"\#(id)","date":"2026-10-03","amount":-75000,"currency":"VND","wallet":"Cash","category":"Coffee","note":"n"}"#
    }

    static func previewJSON(
        token: String = "tok-1", rows: Int = 10, duplicates: [Duplicate] = [], unpaired: [Unpaired] = []
    ) -> String {
        let duplicateItems = duplicates.map { item in
            let pairRow = item.pair ? row(item.id + "p") : "null"
            return #"{"row":\#(row(item.id)),"pairRow":\#(pairRow),"existingId":"t-\#(item.id)","#
                + #""existing":{"date":"2026-10-03","amount":-75000,"description":"d"},"choice":"\#(item.choice.rawValue)"}"#
        }
        let unpairedItems = unpaired.map { item in
            #"{"row":\#(row(item.id)),"reason":"noMatch","choice":"\#(item.choice.rawValue)"}"#
        }
        return #"{"previewToken":"\#(token)","#
            + #""summary":{"rowsToImport":\#(rows),"skipped":0,"invalid":0,"duplicates":\#(duplicates.count),"#
            + #""firstDate":"2026-08-01","lastDate":"2026-09-30","totals":[]},"#
            + #""wallets":[{"name":"Cash","currency":"VND","rowCount":10,"net":0,"defaultChoice":{"create":{}},"#
            + #""choice":{"create":{}},"warnings":[]}],"categories":[],"events":[],"#
            + #""transfers":{"sameCurrencyPairs":0,"fees":0,"crossCurrencyPairs":[],"#
            + #""unpairedLegs":[\#(unpairedItems.joined(separator: ","))]},"#
            + #""duplicates":[\#(duplicateItems.joined(separator: ","))],"invalidRows":[],"warnings":[]}"#
    }

    private func model(
        reader: any ImportFileReading = FixedImportFile(data: Data("xlsx".utf8)), debounce: Duration = .zero
    ) -> ImportFlowModel {
        let sync = sync
        return ImportFlowModel(
            api: api, reader: reader, timeZone: "Asia/Ho_Chi_Minh", syncNow: { sync.count += 1 }, debounce: debounce)
    }

    private func previews() -> [StubAPIClient.Request] {
        api.requests.filter { $0.path == "imports/moneylover/preview" }
    }

    private func commits() -> [StubAPIClient.Request] {
        api.requests.filter { $0.path == "imports/moneylover/commit" }
    }

    private func body(_ request: StubAPIClient.Request?) throws -> String {
        String(decoding: try #require(request?.body), as: UTF8.self)
    }

    private func decisionsField(_ decisions: ImportDecisions) -> String {
        "name=\"decisions\"\r\n\r\n\(decisions.jsonString())\r\n"
    }

    private func opened(_ json: String, debounce: Duration = .zero) async -> ImportFlowModel {
        api.setReply(.json(json), for: Self.previewKey)
        let model = model(debounce: debounce)
        model.open(Self.url)
        await model.settled()
        return model
    }

    @Test func openRejectsLargeFile() async {
        let model = model(reader: FixedImportFile(data: Data(count: (10 << 20) + 1)))

        model.open(Self.url)
        #expect(model.phase == .reading)
        await model.settled()

        #expect(model.phase == .failed(String(localized: "import.error.fileTooLarge")))
        #expect(api.requests.isEmpty)
    }

    @Test func openReportsUnreadableFile() async {
        let model = model(reader: FailingReader())

        model.open(Self.url)
        await model.settled()

        #expect(model.phase == .failed(String(localized: "import.error.unreadable")))
        #expect(api.requests.isEmpty)
    }

    @Test func openRunsPreview() async throws {
        api.setReply(.json(Self.previewJSON(rows: 7)), for: Self.previewKey)
        let model = model(reader: FixedImportFile(data: Data(count: 10 << 20)))

        model.open(Self.url)
        await model.settled()

        #expect(model.phase == .preview)
        #expect(model.preview?.previewToken == "tok-1")
        #expect(model.importCount == 7)
        #expect(previews().count == 1)
        let text = try body(previews().first)
        #expect(text.contains("name=\"timeZone\"\r\n\r\nAsia/Ho_Chi_Minh\r\n"))
        #expect(text.contains("filename=\"export.xlsx\""))
        #expect(text.contains(decisionsField(ImportDecisions())))
    }

    @Test func walletChangeRerunsPreviewDebounced() async throws {
        let model = await opened(Self.previewJSON(), debounce: .milliseconds(30))
        api.setReply(.json(Self.previewJSON(token: "tok-2")), for: Self.previewKey)

        model.setWallet("Cash", .skip)
        model.setCategory("Coffee", .create(parentId: nil))
        model.setWallet("Cash", .merge(accountId: "acc-main"))
        #expect(previews().count == 1)
        #expect(model.isDryRunPending)
        #expect(!model.canCommit)
        await model.settled()

        #expect(previews().count == 2)
        #expect(model.preview?.previewToken == "tok-2")
        #expect(model.phase == .preview)
        let expected = ImportDecisions(
            wallets: ["Cash": .merge(accountId: "acc-main")], categories: ["Coffee": .create(parentId: nil)])
        #expect(model.decisions == expected)
        #expect(try body(previews().last).contains(decisionsField(expected)))
    }

    @Test func mergeTargetChangeResetsDependants() async throws {
        let model = await opened(Self.previewJSON())
        model.setWallet("Bank", .mergeWallet(name: "Cash"))
        model.setWallet("Card", .mergeWallet(name: "Cash"))
        model.setWallet("Trip", .mergeWallet(name: "Other"))
        await model.settled()
        let before = previews().count

        model.setWallet("Cash", .create)
        await model.settled()
        #expect(model.decisions.wallets["Bank"] == .mergeWallet(name: "Cash"))
        #expect(previews().count == before + 1)

        model.setWallet("Cash", .mergeWallet(name: "Trip"))
        await model.settled()

        let expected: [String: WalletChoice] = [
            "Cash": .mergeWallet(name: "Trip"), "Bank": .create, "Card": .create, "Trip": .mergeWallet(name: "Other"),
        ]
        #expect(model.decisions.wallets == expected)
        #expect(previews().count == before + 2)
        #expect(try body(previews().last).contains(decisionsField(ImportDecisions(wallets: expected))))
    }

    @Test func previewRevisionCountsShownPreviews() async {
        let model = await opened(Self.previewJSON())
        #expect(model.previewRevision == 1)

        model.setWallet("Cash", .skip)
        await model.settled()
        #expect(model.previewRevision == 2)

        api.setReply(.failure(.network(.timedOut)), for: Self.previewKey)
        model.setWallet("Cash", .create)
        await model.settled()
        #expect(model.previewRevision == 2)
    }

    @Test func changedOnlyComparesWithFirstPreview() async {
        let model = await opened(
            Self.previewJSON(duplicates: [Duplicate(id: "12"), Duplicate(id: "13")], unpaired: [Unpaired(id: "77")]))
        model.setDuplicate("12", .addSeparate)
        model.setUnpaired("77", .skip)
        #expect(model.isDuplicateChanged("12"))
        #expect(!model.isDuplicateChanged("13"))
        #expect(model.isUnpairedChanged("77"))
        api.setReply(
            .json(
                Self.previewJSON(
                    token: "tok-2",
                    duplicates: [
                        Duplicate(id: "12", choice: .addSeparate), Duplicate(id: "13"),
                        Duplicate(id: "14", choice: .addSeparate),
                    ],
                    unpaired: [Unpaired(id: "77", choice: .skip)])),
            for: Self.previewKey)

        model.setWallet("Cash", .skip)
        await model.settled()

        #expect(model.isDuplicateChanged("12"))
        #expect(!model.isDuplicateChanged("13"))
        #expect(!model.isDuplicateChanged("14"))
        #expect(model.isUnpairedChanged("77"))

        model.setDuplicate("14", .keepExisting)
        model.setUnpaired("77", .import)
        #expect(model.isDuplicateChanged("14"))
        #expect(!model.isUnpairedChanged("77"))

        model.setAllDuplicates(.keepExisting)
        #expect(!model.isDuplicateChanged("12"))
        #expect(model.isDuplicateChanged("14"))
    }

    @Test func staleResponseIsDropped() async {
        let model = await opened(Self.previewJSON())
        let gate = Gate()
        let calls = Mutex(0)
        let firstCancelled = Mutex<Bool?>(nil)
        api.setOnSend { _ in
            let call = calls.withLock { count in
                count += 1
                return count
            }
            if call == 1 {
                await gate.arrive()
                firstCancelled.withLock { $0 = Task.isCancelled }
            }
        }
        api.setReplies([.json(Self.previewJSON(token: "new")), .json(Self.previewJSON(token: "old"))], for: Self.previewKey)

        model.setWallet("Cash", .skip)
        await gate.waitUntilArrived()
        model.setWallet("Cash", .create)
        for _ in 0..<2000 where model.preview?.previewToken != "new" { try? await Task.sleep(for: .milliseconds(1)) }
        #expect(model.preview?.previewToken == "new")
        gate.release()
        await model.settled()

        #expect(model.preview?.previewToken == "new")
        #expect(model.phase == .preview)
        #expect(model.decisions.wallets == ["Cash": .create])
        #expect(firstCancelled.withLock { $0 } == true)
    }

    @Test func duplicateToggleIsLocalAndAdjustsCount() async {
        let model = await opened(
            Self.previewJSON(
                rows: 10,
                duplicates: [Duplicate(id: "12"), Duplicate(id: "20", pair: true), Duplicate(id: "30", choice: .addSeparate)],
                unpaired: [Unpaired(id: "77"), Unpaired(id: "78", choice: .skip)]))
        #expect(model.importCount == 10)

        model.setDuplicate("12", .addSeparate)
        #expect(model.importCount == 11)
        model.setDuplicate("20", .addSeparate)
        #expect(model.importCount == 13)
        model.setDuplicate("30", .keepExisting)
        #expect(model.importCount == 12)
        model.setUnpaired("77", .skip)
        #expect(model.importCount == 11)
        model.setUnpaired("78", .import)
        #expect(model.importCount == 12)
        model.setDuplicate("12", .keepExisting)
        #expect(model.importCount == 11)
        model.setDuplicate("20", .keepExisting)
        #expect(model.importCount == 9)
        await model.settled()

        #expect(previews().count == 1)
        #expect(
            model.decisions.duplicates.exceptions == ["12": .keepExisting, "20": .keepExisting, "30": .keepExisting])
        #expect(model.decisions.unpairedLegs.exceptions == ["77": .skip, "78": .import])
    }

    @Test func bulkSetsDefaultAndClearsExceptions() async {
        let model = await opened(
            Self.previewJSON(
                rows: 10, duplicates: [Duplicate(id: "12"), Duplicate(id: "20", pair: true)],
                unpaired: [Unpaired(id: "77"), Unpaired(id: "78")]))
        model.setDuplicate("12", .keepExisting)
        model.setUnpaired("77", .import)

        model.setAllDuplicates(.addSeparate)
        #expect(model.decisions.duplicates == Exceptions(defaultChoice: .addSeparate))
        #expect(model.importCount == 13)

        model.setAllUnpaired(.skip)
        #expect(model.decisions.unpairedLegs == Exceptions(defaultChoice: .skip))
        #expect(model.importCount == 11)

        model.setDuplicate("12", .keepExisting)
        #expect(model.importCount == 10)
        await model.settled()

        #expect(previews().count == 1)
    }

    @Test func exceptionsForVanishedItemsAreDropped() async throws {
        let model = await opened(
            Self.previewJSON(duplicates: [Duplicate(id: "12"), Duplicate(id: "13")], unpaired: [Unpaired(id: "77")]))
        model.setDuplicate("12", .addSeparate)
        model.setDuplicate("13", .addSeparate)
        model.setUnpaired("77", .skip)
        api.setReply(.json(Self.previewJSON(token: "tok-2", duplicates: [Duplicate(id: "13")])), for: Self.previewKey)
        api.setReply(.json(Self.resultJSON), for: Self.commitKey)

        model.setWallet("Cash", .create)
        await model.settled()

        #expect(model.decisions.duplicates.exceptions == ["13": .addSeparate])
        #expect(model.decisions.unpairedLegs.exceptions.isEmpty)

        model.commit()
        await model.settled()

        let expected = ImportDecisions(wallets: ["Cash": .create], duplicates: Exceptions(exceptions: ["13": .addSeparate]))
        #expect(try body(commits().first).contains(decisionsField(expected)))
    }

    @Test func commitSendsTokenAndDecisionsThenSyncs() async throws {
        let model = await opened(Self.previewJSON(token: "tok-9", duplicates: [Duplicate(id: "12")]))
        api.setReply(.json(Self.resultJSON), for: Self.commitKey)
        model.setDuplicate("12", .addSeparate)

        model.commit()
        #expect(model.phase == .committing)
        await model.settled()

        let result = try JSONCoding.decoder.decode(ImportResult.self, from: Data(Self.resultJSON.utf8))
        #expect(model.phase == .done(result))
        #expect(sync.count == 1)
        #expect(commits().count == 1)
        let text = try body(commits().first)
        #expect(text.contains("name=\"previewToken\"\r\n\r\ntok-9\r\n"))
        #expect(text.contains(decisionsField(ImportDecisions(duplicates: Exceptions(exceptions: ["12": .addSeparate])))))
        #expect(text.contains("filename=\"export.xlsx\""))
    }

    @Test func commitFailureShowsUserMessage() async {
        let model = await opened(Self.previewJSON())
        api.setReply(.failure(.server(status: 500, message: "boom")), for: Self.commitKey)

        model.commit()
        await model.settled()

        #expect(model.phase == .failed(APIError.server(status: 500, message: "boom").userMessage))
        #expect(sync.count == 0)
    }

    @Test func commitConflictReloadsKeepingChoices() async throws {
        let model = await opened(
            Self.previewJSON(duplicates: [Duplicate(id: "12"), Duplicate(id: "13")], unpaired: [Unpaired(id: "77")]))
        model.setWallet("Cash", .skip)
        await model.settled()
        model.setDuplicate("12", .addSeparate)
        model.setUnpaired("77", .skip)
        let before = model.decisions
        api.setReply(
            .json(
                Self.previewJSON(token: "tok-2", duplicates: [Duplicate(id: "12"), Duplicate(id: "13")], unpaired: [Unpaired(id: "77")])),
            for: Self.previewKey)
        api.setReply(.failure(.server(status: 409, message: Self.staleMessage)), for: Self.commitKey)

        model.commit()
        await model.settled()

        #expect(model.phase == .preview)
        #expect(model.notice == String(localized: "import.stale"))
        #expect(model.preview?.previewToken == "tok-2")
        #expect(model.decisions == before)
        #expect(commits().count == 1)
        #expect(api.requests.last?.path == "imports/moneylover/preview")
        #expect(try body(previews().last).contains(decisionsField(before)))
        #expect(sync.count == 0)

        model.setCategory("Coffee", .create(parentId: nil))
        #expect(model.notice == nil)
    }

    @Test func walletChangeClearsNotice() async {
        let model = await opened(Self.previewJSON())
        api.setReply(.failure(.server(status: 409, message: Self.staleMessage)), for: Self.commitKey)
        model.commit()
        await model.settled()
        #expect(model.notice == String(localized: "import.stale"))

        model.setWallet("Cash", .skip)

        #expect(model.notice == nil)
    }

    @Test func choicesAreIgnoredWhileCommitting() async throws {
        let model = await opened(Self.previewJSON(duplicates: [Duplicate(id: "12")], unpaired: [Unpaired(id: "77")]))
        api.setReply(.json(Self.resultJSON), for: Self.commitKey)
        let gate = Gate()
        api.setOnSend { _ in await gate.arrive() }
        let before = model.decisions

        model.commit()
        await gate.waitUntilArrived()
        model.setWallet("Cash", .skip)
        model.setCategory("Coffee", .create(parentId: nil))
        model.setDuplicate("12", .addSeparate)
        model.setUnpaired("77", .skip)
        model.setAllDuplicates(.addSeparate)
        model.setAllUnpaired(.skip)
        #expect(model.decisions == before)
        gate.release()
        await model.settled()

        let result = try JSONCoding.decoder.decode(ImportResult.self, from: Data(Self.resultJSON.utf8))
        #expect(model.phase == .done(result))
        #expect(sync.count == 1)
        #expect(previews().count == 1)

        model.setWallet("Cash", .skip)
        await model.settled()
        #expect(model.phase == .done(result))
        #expect(model.decisions == before)
        #expect(previews().count == 1)
    }

    @Test func retryRerunsFailedPreview() async {
        api.setReplies(
            [.failure(.network(.notConnectedToInternet)), .json(Self.previewJSON(token: "tok-2"))], for: Self.previewKey)
        let model = model()
        model.open(Self.url)
        await model.settled()
        #expect(model.phase == .failed(APIError.network(.notConnectedToInternet).userMessage))

        model.retry()
        await model.settled()

        #expect(model.phase == .preview)
        #expect(model.preview?.previewToken == "tok-2")
        #expect(previews().count == 2)
    }

    @Test func retryAfterCommitErrorReloadsPreview() async {
        let model = await opened(Self.previewJSON())
        api.setReply(.failure(.server(status: 500, message: "boom")), for: Self.commitKey)
        model.commit()
        await model.settled()
        api.setReply(.json(Self.previewJSON(token: "tok-2")), for: Self.previewKey)

        model.retry()
        await model.settled()

        #expect(model.phase == .preview)
        #expect(model.preview?.previewToken == "tok-2")
        #expect(commits().count == 1)
    }

    @Test func retryAfterCommitFailureResetsDuplicateChoices() async throws {
        let model = await opened(
            Self.previewJSON(duplicates: [Duplicate(id: "12"), Duplicate(id: "13")], unpaired: [Unpaired(id: "77")]))
        model.setWallet("Cash", .skip)
        await model.settled()
        model.setAllDuplicates(.addSeparate)
        model.setDuplicate("13", .keepExisting)
        model.setUnpaired("77", .skip)
        api.setReply(.failure(.network(.timedOut)), for: Self.commitKey)
        model.commit()
        await model.settled()
        #expect(model.phase == .failed(APIError.network(.timedOut).userMessage))
        api.setReply(.json(Self.previewJSON(token: "tok-3", duplicates: [Duplicate(id: "12")])), for: Self.previewKey)

        model.retry()
        await model.settled()

        let expected = ImportDecisions(wallets: ["Cash": .skip])
        #expect(model.phase == .preview)
        #expect(model.preview?.previewToken == "tok-3")
        #expect(model.decisions == expected)
        #expect(model.notice == String(localized: "import.retryReset"))
        #expect(try body(previews().last).contains(decisionsField(expected)))
        #expect(commits().count == 1)

        api.setReply(.failure(.network(.timedOut)), for: Self.previewKey)
        model.setDuplicate("12", .addSeparate)
        model.setWallet("Cash", .create)
        await model.settled()
        api.setReply(.json(Self.previewJSON(token: "tok-4", duplicates: [Duplicate(id: "12")])), for: Self.previewKey)
        model.retry()
        await model.settled()
        #expect(model.decisions.duplicates.exceptions == ["12": .addSeparate])
    }

    @Test func walletEditAfterCommitFailureResetsChoices() async throws {
        let model = await opened(Self.previewJSON(duplicates: [Duplicate(id: "12")], unpaired: [Unpaired(id: "77")]))
        model.setDuplicate("12", .addSeparate)
        model.setUnpaired("77", .skip)
        api.setReply(.failure(.network(.timedOut)), for: Self.commitKey)
        model.commit()
        await model.settled()
        api.setReply(
            .json(Self.previewJSON(token: "tok-2", duplicates: [Duplicate(id: "12")], unpaired: [Unpaired(id: "77")])),
            for: Self.previewKey)

        model.setWallet("Cash", .skip)
        await model.settled()

        let expected = ImportDecisions(wallets: ["Cash": .skip])
        #expect(model.phase == .preview)
        #expect(model.decisions == expected)
        #expect(model.notice == String(localized: "import.retryReset"))
        #expect(try body(previews().last).contains(decisionsField(expected)))

        model.setDuplicate("12", .addSeparate)
        model.setCategory("Coffee", .create(parentId: nil))
        #expect(model.notice == nil)
        api.setReply(.failure(.network(.timedOut)), for: Self.previewKey)
        await model.settled()
        api.setReply(.json(Self.previewJSON(token: "tok-3", duplicates: [Duplicate(id: "12")])), for: Self.previewKey)
        model.retry()
        await model.settled()

        #expect(model.phase == .preview)
        #expect(model.decisions.duplicates.exceptions == ["12": .addSeparate])
        #expect(model.notice == nil)
    }

    @Test func alreadyRunningConflictIsTreatedAsFailure() async throws {
        let model = await opened(Self.previewJSON(duplicates: [Duplicate(id: "12")]))
        model.setDuplicate("12", .addSeparate)
        api.setReply(.failure(.server(status: 409, message: Self.runningMessage)), for: Self.commitKey)

        model.commit()
        await model.settled()

        #expect(model.phase == .failed(APIError.server(status: 409, message: Self.runningMessage).userMessage))
        #expect(previews().count == 1)
        #expect(model.notice == nil)

        model.retry()
        await model.settled()

        #expect(model.phase == .preview)
        #expect(model.decisions == ImportDecisions())
        #expect(model.notice == String(localized: "import.retryReset"))
        #expect(commits().count == 1)
    }

    @Test func retryDoesNothingWithoutFile() async {
        let model = model(reader: FixedImportFile(data: Data(count: (10 << 20) + 1)))
        model.open(Self.url)
        await model.settled()

        model.retry()
        await model.settled()

        #expect(model.phase == .failed(String(localized: "import.error.fileTooLarge")))
        #expect(api.requests.isEmpty)
    }

    @Test func readerSizeErrorShowsFileTooLarge() async {
        let model = model(reader: TooLargeReader())

        model.open(Self.url)
        await model.settled()

        #expect(model.phase == .failed(String(localized: "import.error.fileTooLarge")))
        #expect(api.requests.isEmpty)
    }

    @Test func liveReaderRejectsLargeFileBeforeReading() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).xlsx")
        try Data("abcd".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        await #expect(throws: ImportFileError.tooLarge) { try await LiveImportFileReader(maxSize: 3).read(url) }
        #expect(try await LiveImportFileReader(maxSize: 4).read(url) == Data("abcd".utf8))
    }

    @Test func releasingModelCancelsWork() async {
        api.setReply(.json(Self.previewJSON()), for: Self.previewKey)
        let gate = Gate()
        let cancelled = Mutex<Bool?>(nil)
        api.setOnSend { _ in
            await gate.arrive()
            cancelled.withLock { $0 = Task.isCancelled }
        }
        var model: ImportFlowModel? = model()
        weak let released = model

        model?.open(Self.url)
        await gate.waitUntilArrived()
        model = nil
        #expect(released == nil)
        gate.release()
        for _ in 0..<400 where cancelled.withLock({ $0 }) == nil { try? await Task.sleep(for: .milliseconds(5)) }

        #expect(cancelled.withLock { $0 } == true)
    }

    @Test func cancelStopsWork() async {
        let model = await opened(Self.previewJSON(), debounce: .milliseconds(20))
        model.setWallet("Cash", .skip)

        model.cancel()
        await model.settled()

        #expect(model.phase == .idle)
        #expect(model.preview == nil)
        #expect(model.decisions == ImportDecisions())
        #expect(previews().count == 1)
    }

    @Test func cancelDropsInFlightPreview() async {
        api.setReply(.json(Self.previewJSON()), for: Self.previewKey)
        let gate = Gate()
        api.setOnSend { _ in await gate.arrive() }
        let model = model()

        model.open(Self.url)
        await gate.waitUntilArrived()
        model.cancel()
        gate.release()
        await model.settled()

        #expect(model.phase == .idle)
        #expect(model.preview == nil)
    }

    @Test func modelIsReleasedAfterClose() async {
        api.setReply(.json(Self.previewJSON()), for: Self.previewKey)
        let gate = Gate()
        api.setOnSend { _ in await gate.arrive() }
        var model: ImportFlowModel? = model()
        weak let released = model

        model?.open(Self.url)
        await gate.waitUntilArrived()
        model?.cancel()
        model = nil

        #expect(released == nil)
        gate.release()
    }
}
