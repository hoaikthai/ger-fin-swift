import Foundation
import Observation

@MainActor
@Observable
final class FailedChangesModel {
    private(set) var changes: [FailedChange] = []
    private(set) var errorMessage: String?

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let writer: ChangeWriter

    init(reader: LocalReader, writer: ChangeWriter) {
        self.reader = reader
        self.writer = writer
    }

    func reload() {
        do {
            changes = try reader.failedChanges()
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    /// The writer's `onWrite` schedules the next sync.
    func retry(_ change: FailedChange) {
        perform { try writer.retry(seq: change.id) }
    }

    func discard(_ change: FailedChange) {
        perform { try writer.discard(seq: change.id) }
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
            reload()
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }
}
