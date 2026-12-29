import Foundation

enum CategorySuggestions {
    static let limit = 7

    static func top(_ candidates: [CategoryDTO], usage: [String: Int], selectedId: String?) -> [CategoryOption] {
        let used =
            candidates
            .filter { usage[$0.id, default: 0] > 0 }
            .sorted {
                let left = usage[$0.id, default: 0]
                let right = usage[$1.id, default: 0]
                if left != right { return left > right }
                return byName($0, $1)
            }
        let usedIds = Set(used.map(\.id))
        let parents = candidates.filter { $0.parentId == nil && !usedIds.contains($0.id) }.sorted(by: byName)
        var picked = Array((used + parents).prefix(limit))
        if let selectedId, !picked.contains(where: { $0.id == selectedId }),
            let selected = candidates.first(where: { $0.id == selectedId })
        {
            if picked.count == limit { picked.removeLast() }
            picked.append(selected)
        }
        return picked.map { CategoryOption($0) }
    }

    static func groups(_ candidates: [CategoryDTO]) -> [CategoryGroup] {
        let ids = Set(candidates.map(\.id))
        let children = Dictionary(grouping: candidates.filter { $0.parentId.map(ids.contains) ?? false }, by: \.parentId)
        return
            candidates
            .filter { $0.parentId.map(ids.contains) != true }
            .sorted(by: byName)
            .map { parent in
                CategoryGroup(
                    parent: CategoryOption(parent),
                    children: (children[parent.id] ?? []).sorted(by: byName).map { CategoryOption($0) })
            }
    }

    static func filter(_ groups: [CategoryGroup], query: String) -> [CategoryGroup] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return groups }
        return groups.compactMap { group in
            if matches(group.parent, trimmed) { return group }
            let matching = group.children.filter { matches($0, trimmed) }
            return matching.isEmpty ? nil : CategoryGroup(parent: group.parent, children: matching)
        }
    }

    private static func matches(_ option: CategoryOption, _ query: String) -> Bool {
        option.name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    private static func byName(_ lhs: CategoryDTO, _ rhs: CategoryDTO) -> Bool {
        lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }
}
