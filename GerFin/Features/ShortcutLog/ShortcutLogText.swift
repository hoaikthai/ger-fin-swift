import Foundation

enum ShortcutLogText {
    static func result(_ result: ShortcutRunEntry.Result) -> String {
        switch result {
        case .added(let amount, let currency, let category, nil):
            String(localized: "shortcutLog.result.added \(Formatters.currency(amount, code: currency)) \(category)")
        case .added(let amount, let currency, let category, let converted?):
            String(
                localized:
                    "shortcutLog.result.addedConverted \(Formatters.currency(amount, code: currency)) \(converted) \(category)"
            )
        case .alreadyAdded(let amount, let currency):
            String(localized: "shortcutLog.result.alreadyAdded \(Formatters.currency(amount, code: currency))")
        case .failed(let message):
            String(localized: "shortcutLog.result.failed \(message)")
        }
    }

    static func action(_ action: ShortcutRunEntry.Action) -> String {
        switch action {
        case .applePay: String(localized: "shortcutLog.action.applePay")
        case .notification: String(localized: "shortcutLog.action.notification")
        }
    }

    static func actionName(_ action: ShortcutRunEntry.Action) -> String {
        switch action {
        case .applePay: String(localized: "shortcutLog.actionName.applePay")
        case .notification: String(localized: "shortcutLog.actionName.notification")
        }
    }

    static func meta(_ entry: ShortcutRunEntry, calendar: Calendar) -> String {
        let parts = [time(entry.date, calendar: calendar), action(entry.action), entry.accountName]
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    static func dayTitle(_ date: Date, calendar: Calendar, now: Date) -> String {
        if calendar.isDate(date, inSameDayAs: now) {
            return String(localized: "shortcutLog.today")
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return String(localized: "shortcutLog.yesterday")
        }
        var style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday(.wide).day().month(.wide)
        if calendar.component(.year, from: date) != calendar.component(.year, from: now) {
            style = style.year()
        }
        return date.formatted(style)
    }

    static func dateTime(_ date: Date, calendar: Calendar, now: Date) -> String {
        let day = dayTitle(date, calendar: calendar, now: now)
        return String(localized: "shortcutLog.dateTime \(day) \(time(date, calendar: calendar))")
    }

    private static func time(_ date: Date, calendar: Calendar) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, calendar: calendar, timeZone: calendar.timeZone))
    }
}
