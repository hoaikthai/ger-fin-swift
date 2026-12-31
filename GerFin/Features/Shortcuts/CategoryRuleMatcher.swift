import Foundation

enum CategoryRuleMatcher {
    static func match(
        text: String, type: TransactionType, rules: [CategoryRuleDTO], categories: [CategoryDTO],
        hiddenIds: Set<String>
    ) -> CategoryRuleDTO? {
        let folded = TextFolding.fold(text)
        let usable = Set(categories.filter { $0.type == type.rawValue && !hiddenIds.contains($0.id) }.map(\.id))
        var best: (rule: CategoryRuleDTO, keyword: String)?
        for rule in rules where usable.contains(rule.categoryId) {
            let keyword = TextFolding.fold(rule.keyword.trimmingCharacters(in: .whitespacesAndNewlines))
            guard !keyword.isEmpty, folded.contains(keyword) else { continue }
            guard let current = best else {
                best = (rule, keyword)
                continue
            }
            if keyword.count > current.keyword.count
                || (keyword.count == current.keyword.count && isNewer(rule, than: current.rule))
            {
                best = (rule, keyword)
            }
        }
        return best?.rule
    }

    private static func isNewer(_ rule: CategoryRuleDTO, than other: CategoryRuleDTO) -> Bool {
        (rule.createdAt ?? .distantFuture) > (other.createdAt ?? .distantFuture)
    }
}
