import Foundation

extension Array where Element == AccountDTO {
    func sortedByName() -> [AccountDTO] {
        sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func sortedByUsage(_ usage: [String: Int]) -> [AccountDTO] {
        sorted {
            let left = usage[$0.id, default: 0]
            let right = usage[$1.id, default: 0]
            if left != right { return left > right }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
}
