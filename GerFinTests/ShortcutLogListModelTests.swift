import Foundation
import Testing

@testable import GerFin

@MainActor
final class ShortcutLogListModelTests {
    private let directory: URL
    private let fileURL: URL
    private let calendar: Calendar
    private let now: Date

    init() throws {
        directory = FileManager.default.temporaryDirectory.appending(path: "ShortcutLogListModelTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appending(path: "shortcut-log.json")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .gmt
        self.calendar = calendar
        now = calendar.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 15, minute: 0)) ?? .now
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }

    private func entry(_ input: String, hoursAgo: Double = 0, result: ShortcutRunEntry.Result? = nil) -> ShortcutRunEntry {
        ShortcutRunEntry(
            id: UUID(), date: now.addingTimeInterval(-hoursAgo * 3600), action: .notification, input: input,
            accountName: "Techcombank VND",
            result: result ?? .added(amount: -120_000, currency: "VND", category: "Restaurants", categoryIcon: nil, converted: nil))
    }

    private func model(_ log: ShortcutRunLog) -> ShortcutLogListModel {
        ShortcutLogListModel(log: log, calendar: calendar, now: { [now] in now })
    }

    @Test func startsEmptyUntilLoaded() {
        let log = ShortcutRunLog(fileURL: fileURL)
        log.append(entry("first"))

        #expect(model(log).entries.isEmpty)
    }

    @Test func loadShowsEntriesNewestFirst() {
        let log = ShortcutRunLog(fileURL: fileURL)
        let first = entry("first", hoursAgo: 2)
        let second = entry("second", hoursAgo: 1)
        log.append(first)
        log.append(second)
        let model = model(log)

        model.load()

        #expect(model.entries == [second, first])
    }

    @Test func loadPicksUpRunsAddedLater() {
        let log = ShortcutRunLog(fileURL: fileURL)
        let model = model(log)
        model.load()
        let later = entry("later")
        log.append(later)

        model.load()

        #expect(model.entries == [later])
    }

    @Test func clearEmptiesModelAndLog() {
        let log = ShortcutRunLog(fileURL: fileURL)
        log.append(entry("first"))
        let model = model(log)
        model.load()

        model.clear()

        #expect(model.entries.isEmpty)
        #expect(log.entries.isEmpty)
        #expect(ShortcutRunLog(fileURL: fileURL).entries.isEmpty)
    }

    @Test func groupsEntriesByDayWithTodayAndYesterday() {
        let log = ShortcutRunLog(fileURL: fileURL)
        let older = entry("older", hoursAgo: 72)
        let yesterday = entry("yesterday", hoursAgo: 20)
        let earlyToday = entry("earlyToday", hoursAgo: 14)
        let today = entry("today", hoursAgo: 1)
        for item in [older, yesterday, earlyToday, today] { log.append(item) }
        let model = model(log)

        model.load()

        #expect(model.days.map(\.entries) == [[today, earlyToday], [yesterday], [older]])
        #expect(model.days[0].title == String(localized: "shortcutLog.today"))
        #expect(model.days[1].title == String(localized: "shortcutLog.yesterday"))
        #expect(model.days[2].title == ShortcutLogText.dayTitle(older.date, calendar: calendar, now: now))
        #expect(model.days[2].title.contains("29"))
    }

    @Test func groupsOutOfOrderDatesIntoOneSectionPerDay() {
        let log = ShortcutRunLog(fileURL: fileURL)
        let firstToday = entry("firstToday", hoursAgo: 2)
        let yesterday = entry("yesterday", hoursAgo: 24)
        let laterToday = entry("laterToday", hoursAgo: 1)
        for item in [firstToday, yesterday, laterToday] { log.append(item) }
        let model = model(log)

        model.load()

        #expect(model.days.map(\.entries) == [[laterToday, firstToday], [yesterday]])
        #expect(Set(model.days.map(\.id)).count == model.days.count)
    }

    @Test func showsTheCategoryIconWhenPresent() {
        #expect(
            ShortcutLogText.result(
                .added(amount: -120_000, currency: "VND", category: "Restaurants", categoryIcon: "\u{1F35C}", converted: nil))
                == "Added \u{2212}₫120,000 · \u{1F35C} Restaurants")
        #expect(
            ShortcutLogText.result(
                .added(amount: -300_000, currency: "VND", category: "Shopping", categoryIcon: "\u{1F6CD}", converted: "EUR 12.50"))
                == "Added \u{2212}₫300,000 (EUR 12.50) · \u{1F6CD} Shopping")
    }

    @Test func describesEachResult() {
        #expect(
            ShortcutLogText.result(.added(amount: -120_000, currency: "VND", category: "Restaurants", categoryIcon: nil, converted: nil))
                == "Added \u{2212}₫120,000 · Restaurants")
        #expect(
            ShortcutLogText.result(
                .added(amount: -300_000, currency: "VND", category: "Shopping", categoryIcon: nil, converted: "EUR 12.50"))
                == "Added \u{2212}₫300,000 (EUR 12.50) · Shopping")
        #expect(ShortcutLogText.result(.alreadyAdded(amount: -250_000, currency: "VND")) == "Already added \u{2212}₫250,000")
        #expect(
            ShortcutLogText.result(.failed(message: "several amounts in the text"))
                == "Failed: several amounts in the text")
    }

    @Test func metaLineJoinsTimeActionAndAccount() {
        let run = entry("text", hoursAgo: 0.5)
        let time = run.date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, calendar: calendar, timeZone: calendar.timeZone))

        #expect(ShortcutLogText.meta(run, calendar: calendar) == "\(time) · Notification · Techcombank VND")
    }

    @Test func metaLineLeavesOutAMissingAccount() {
        let run = ShortcutRunEntry(
            id: UUID(), date: now, action: .applePay, input: "₫45,000", accountName: "",
            result: .failed(message: "x"))
        let time = run.date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, calendar: calendar, timeZone: calendar.timeZone))

        #expect(ShortcutLogText.meta(run, calendar: calendar) == "\(time) · Apple Pay")
    }
}
