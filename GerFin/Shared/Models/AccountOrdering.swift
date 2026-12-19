import Foundation

extension Array where Element == AccountDTO {
    func sortedByName() -> [AccountDTO] {
        sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
