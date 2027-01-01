import Foundation
import Testing

@testable import GerFin

@MainActor
final class ShortcutRunLogTests {
    private let directory: URL
    private let fileURL: URL

    init() throws {
        directory = FileManager.default.temporaryDirectory.appending(path: "ShortcutRunLogTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appending(path: "shortcut-log.json")
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }

    private func entry(_ input: String, date: Date = Date(timeIntervalSince1970: 1_800_000_000)) -> ShortcutRunEntry {
        ShortcutRunEntry(
            id: UUID(), date: date, action: .notification, input: input, accountName: "Cash",
            result: .added(amount: -120_000, currency: "VND", category: "Food", categoryIcon: nil, converted: nil))
    }

    @Test func startsEmptyWithoutAFile() {
        #expect(ShortcutRunLog(fileURL: fileURL).entries.isEmpty)
    }

    @Test func appendKeepsNewestFirst() {
        let log = ShortcutRunLog(fileURL: fileURL)
        let first = entry("first")
        let second = entry("second")

        log.append(first)
        log.append(second)

        #expect(log.entries == [second, first])
    }

    @Test func entryPastTheLimitDropsTheOldest() {
        let log = ShortcutRunLog(fileURL: fileURL)
        let entries = (0...100).map { entry("run \($0)") }

        entries.forEach(log.append)

        #expect(log.entries.count == 100)
        #expect(log.entries.first == entries.last)
        #expect(log.entries.last == entries[1])
        #expect(!log.entries.contains(entries[0]))
        #expect(ShortcutRunLog(fileURL: fileURL).entries.count == 100)
    }

    @Test func customLimitIsKept() {
        let log = ShortcutRunLog(fileURL: fileURL, limit: 2)
        let entries = (0..<3).map { entry("run \($0)") }

        entries.forEach(log.append)

        #expect(log.entries == [entries[2], entries[1]])
    }

    @Test func entriesSurviveANewLogOnTheSameFile() {
        let log = ShortcutRunLog(fileURL: fileURL)
        let saved = [
            entry("one"),
            ShortcutRunEntry(
                id: UUID(), date: Date(timeIntervalSince1970: 1_800_000_100), action: .applePay,
                input: "12,50 $ · APPLE.COM", accountName: "Card",
                result: .added(amount: -312_500, currency: "VND", category: "Apps", categoryIcon: nil, converted: "$12.50")),
            ShortcutRunEntry(
                id: UUID(), date: Date(timeIntervalSince1970: 1_800_000_200), action: .notification,
                input: "-50.000 VND", accountName: "Cash", result: .alreadyAdded(amount: -50_000, currency: "VND")),
            ShortcutRunEntry(
                id: UUID(), date: Date(timeIntervalSince1970: 1_800_000_300), action: .notification,
                input: "hello", accountName: "", result: .failed(message: "No amount")),
        ]

        saved.forEach(log.append)

        #expect(ShortcutRunLog(fileURL: fileURL).entries == saved.reversed())
    }

    @Test func corruptFileReadsAsEmptyAndAcceptsNewEntries() throws {
        try Data("not json".utf8).write(to: fileURL)
        let log = ShortcutRunLog(fileURL: fileURL)
        let fresh = entry("fresh")

        #expect(log.entries.isEmpty)
        log.append(fresh)

        #expect(log.entries == [fresh])
        #expect(ShortcutRunLog(fileURL: fileURL).entries == [fresh])
    }

    @Test func transientReadFailureKeepsTheHistoryOnDisk() {
        let history = [entry("old one"), entry("old two")]
        let writer = ShortcutRunLog(fileURL: fileURL)
        history.forEach(writer.append)
        let reader = SwitchableReader()
        let log = ShortcutRunLog(fileURL: fileURL, readData: reader.read)
        let fresh = entry("fresh")

        #expect(log.entries.isEmpty)
        log.append(fresh)

        #expect(log.entries == [fresh])
        #expect(ShortcutRunLog(fileURL: fileURL).entries == history.reversed())

        reader.fails = false

        #expect(log.entries == [fresh] + history.reversed())
        #expect(ShortcutRunLog(fileURL: fileURL).entries == [fresh] + history.reversed())
    }

    @Test func missingFileReadsAsEmptyWithoutRetrying() {
        let reader = SwitchableReader()
        reader.fails = false
        let log = ShortcutRunLog(fileURL: fileURL, readData: reader.read)

        #expect(log.entries.isEmpty)
        #expect(log.entries.isEmpty)
        #expect(reader.calls == 1)
    }

    @Test func clearEmptiesTheFile() {
        let log = ShortcutRunLog(fileURL: fileURL)
        log.append(entry("one"))

        log.clear()

        #expect(log.entries.isEmpty)
        #expect(ShortcutRunLog(fileURL: fileURL).entries.isEmpty)
    }

    @Test func writeFailureIsIgnored() {
        let log = ShortcutRunLog(fileURL: directory.appending(path: "missing/shortcut-log.json"))
        let kept = entry("kept")

        log.append(kept)
        log.clear()
        log.append(kept)

        #expect(log.entries == [kept])
    }

    @Test func defaultURLIsInApplicationSupport() {
        let url = ShortcutRunLog.defaultURL()

        #expect(url.lastPathComponent == "shortcut-log.json")
        #expect(url.deletingLastPathComponent() == URL.applicationSupportDirectory)
        #expect(FileManager.default.fileExists(atPath: URL.applicationSupportDirectory.path(percentEncoded: false)))
    }

    @Test func entryWithAnIconRoundTrips() {
        let log = ShortcutRunLog(fileURL: fileURL)
        let withIcon = ShortcutRunEntry(
            id: UUID(), date: Date(timeIntervalSince1970: 1_800_000_000), action: .applePay, input: "45.000 ₫",
            accountName: "Cash",
            result: .added(amount: -45_000, currency: "VND", category: "Restaurants", categoryIcon: "\u{1F35C}", converted: nil))

        log.append(withIcon)

        #expect(ShortcutRunLog(fileURL: fileURL).entries == [withIcon])
    }

    @Test func entryWrittenWithoutAnIconStillDecodes() throws {
        let id = UUID()
        let json = """
            [{"id":"\(id.uuidString)","date":0,"action":"notification","input":"Debit","accountName":"Cash",\
            "result":{"added":{"amount":-120000,"currency":"VND","category":"Food","converted":null}}}]
            """
        try Data(json.utf8).write(to: fileURL)

        let entry = try #require(ShortcutRunLog(fileURL: fileURL).entries.first)

        #expect(entry.id == id)
        #expect(entry.result == .added(amount: -120_000, currency: "VND", category: "Food", categoryIcon: nil, converted: nil))
    }
}

@MainActor
private final class SwitchableReader {
    var fails = true
    var calls = 0

    func read(_ url: URL) throws -> Data {
        calls += 1
        if fails { throw CocoaError(.fileReadNoPermission) }
        return try Data(contentsOf: url)
    }
}
