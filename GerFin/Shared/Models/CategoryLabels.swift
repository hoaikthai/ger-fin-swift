import Foundation

struct CategoryLabels {
    private let categories: [String: CategoryDTO]

    init(_ categories: [CategoryDTO]) {
        self.categories = Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func name(_ id: String) -> String? {
        categories[id]?.name
    }

    func icon(_ id: String) -> String? {
        categories[id].map(EmojiIcon.category)
    }
}
