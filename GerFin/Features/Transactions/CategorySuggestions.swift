import Foundation

enum CategorySuggestions {
    static let limit = 3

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
        return picked.map { CategoryOption($0, uses: usage[$0.id, default: 0]) }
    }

    static func groups(_ candidates: [CategoryDTO], usage: [String: Int]) -> [CategoryGroup] {
        let ids = Set(candidates.map(\.id))
        let children = Dictionary(grouping: candidates.filter { $0.parentId.map(ids.contains) ?? false }, by: \.parentId)
        let entries =
            candidates
            .filter { $0.parentId.map(ids.contains) != true }
            .map { parent -> (parent: CategoryDTO, children: [CategoryDTO], total: Int) in
                let kids = (children[parent.id] ?? []).sorted { byUse($0, $1, usage) }
                let total = kids.reduce(usage[parent.id, default: 0]) { $0 + usage[$1.id, default: 0] }
                return (parent, kids, total)
            }
            .sorted { lhs, rhs in
                lhs.total != rhs.total ? lhs.total > rhs.total : byName(lhs.parent, rhs.parent)
            }
        return entries.map { entry in
            CategoryGroup(
                parent: CategoryOption(entry.parent, uses: entry.total),
                children: entry.children.map { CategoryOption($0, uses: usage[$0.id, default: 0]) })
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

    private static func byUse(_ lhs: CategoryDTO, _ rhs: CategoryDTO, _ usage: [String: Int]) -> Bool {
        let left = usage[lhs.id, default: 0]
        let right = usage[rhs.id, default: 0]
        return left != right ? left > right : byName(lhs, rhs)
    }

    private static func byName(_ lhs: CategoryDTO, _ rhs: CategoryDTO) -> Bool {
        lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }
}
