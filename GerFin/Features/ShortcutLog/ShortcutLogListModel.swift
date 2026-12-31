import Foundation
import Observation

@MainActor
@Observable
final class ShortcutLogListModel {
    private(set) var entries: [ShortcutRunEntry] = []
    private(set) var days: [ShortcutLogDay] = []

    @ObservationIgnored private let log: ShortcutRunLog
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let now: () -> Date

    init(log: ShortcutRunLog, calendar: Calendar = .current, now: @escaping () -> Date = Date.init) {
        self.log = log
        self.calendar = calendar
        self.now = now
    }

    var isEmpty: Bool { entries.isEmpty }

    func load() {
        entries = log.entries
        let today = now()
        let byDay = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.date) }
        days = byDay.keys.sorted(by: >).map { start in
            ShortcutLogDay(
                id: start, title: ShortcutLogText.dayTitle(start, calendar: calendar, now: today),
                entries: byDay[start] ?? [])
        }
    }

    func clear() {
        log.clear()
        load()
    }

    func dateTime(_ entry: ShortcutRunEntry) -> String {
        ShortcutLogText.dateTime(entry.date, calendar: calendar, now: now())
    }

    func meta(_ entry: ShortcutRunEntry) -> String {
        ShortcutLogText.meta(entry, calendar: calendar)
    }
}
