import Foundation
import Observation

@MainActor
@Observable
final class EventFormModel {
    static let maxNameLength = 100

    private(set) var errorMessage: String?
    var name = ""
    var hasDates = false
    var startDate: Date
    var endDate: Date
    var isArchived = false

    private var pickedIcon: String?

    let isEditing: Bool
    let unlinkCount: Int

    @ObservationIgnored private let repository: EventRepository
    @ObservationIgnored private let original: EventDTO?
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let takenNames: Set<String>

    init(
        reader: LocalReader, repository: EventRepository, editing: EventDTO? = nil,
        now: @escaping () -> Date = Date.init, calendar: Calendar = .current
    ) {
        self.repository = repository
        self.calendar = calendar
        original = editing
        isEditing = editing != nil
        takenNames = Set(
            ((try? reader.events()) ?? []).filter { $0.id != editing?.id }.map { $0.name.lowercased() })
        let today = calendar.startOfDay(for: now())
        startDate = today
        endDate = today
        if let editing {
            unlinkCount = (try? reader.transactions(eventId: editing.id).count) ?? 0
            name = editing.name
            isArchived = editing.isArchived
            if let start = editing.startDate, let end = editing.endDate {
                hasDates = true
                startDate = EventDays.local(start, calendar: calendar)
                endDate = EventDays.local(end, calendar: calendar)
            }
        } else {
            unlinkCount = 0
        }
    }

    var icon: String {
        if let pickedIcon { return pickedIcon }
        return original.map(EmojiIcon.event) ?? EmojiIcon.eventFallback
    }

    var nameError: String? {
        if trimmedName.unicodeScalars.count > Self.maxNameLength { return String(localized: "validation.event.nameTooLong") }
        if takenNames.contains(trimmedName.lowercased()) { return String(localized: "validation.event.nameTaken") }
        return nil
    }

    var dateError: String? {
        guard hasDates, calendar.startOfDay(for: endDate) < calendar.startOfDay(for: startDate) else { return nil }
        return String(localized: "validation.event.endBeforeStart")
    }

    var canSave: Bool {
        guard !trimmedName.isEmpty, nameError == nil, dateError == nil else { return false }
        return !isEditing || edit != nil
    }

    func save() -> Bool {
        guard canSave else { return false }
        do {
            if let original {
                if let edit { try repository.update(original.id, edit) }
            } else {
                try repository.create(
                    name: trimmedName, startDate: hasDates ? wire(startDate) : nil,
                    endDate: hasDates ? wire(endDate) : nil, isArchived: isArchived, icon: icon)
            }
            errorMessage = nil
            return true
        } catch {
            errorMessage = String(localized: "errors.unexpected")
            return false
        }
    }

    func pickIcon(_ emoji: String) {
        guard let value = EmojiRule.normalized(emoji) else { return }
        pickedIcon = value
    }

    func delete() -> Bool {
        guard let original else { return false }
        do {
            try repository.delete(original.id)
            errorMessage = nil
            return true
        } catch {
            errorMessage = String(localized: "errors.unexpected")
            return false
        }
    }

    func dismissError() {
        errorMessage = nil
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func wire(_ date: Date) -> Date {
        RecurrenceSchedule.wireDay(date, calendar: calendar)
    }

    private var edit: EventRepository.Edit? {
        guard let original else { return nil }
        var edit = EventRepository.Edit()
        if trimmedName != original.name { edit.name = trimmedName }
        if isArchived != original.isArchived { edit.isArchived = isArchived }
        if let pickedIcon, pickedIcon != EmojiIcon.event(original) { edit.icon = pickedIcon }
        if let originalStart = original.startDate, let originalEnd = original.endDate {
            if !hasDates {
                edit.dates = .clear
            } else if !calendar.isDate(startDate, inSameDayAs: EventDays.local(originalStart, calendar: calendar))
                || !calendar.isDate(endDate, inSameDayAs: EventDays.local(originalEnd, calendar: calendar))
            {
                edit.dates = .set(start: wire(startDate), end: wire(endDate))
            }
        } else if hasDates {
            edit.dates = .set(start: wire(startDate), end: wire(endDate))
        }
        return edit.name == nil && edit.dates == nil && edit.isArchived == nil && edit.icon == nil ? nil : edit
    }
}
