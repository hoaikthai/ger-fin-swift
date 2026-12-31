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
        var grouped: [ShortcutLogDay] = []
        for entry in entries {
            let start = calendar.startOfDay(for: entry.date)
            if let last = grouped.last, last.id == start {
                grouped[grouped.count - 1] = ShortcutLogDay(id: start, title: last.title, entries: last.entries + [entry])
            } else {
                grouped.append(
                    ShortcutLogDay(
                        id: start, title: ShortcutLogText.dayTitle(entry.date, calendar: calendar, now: today),
                        entries: [entry]))
            }
        }
        days = grouped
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
