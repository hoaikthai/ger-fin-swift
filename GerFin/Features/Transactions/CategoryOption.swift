import Foundation

struct CategoryOption: Identifiable, Equatable {
    let id: String
    let name: String
    let symbol: String

    init(id: String, name: String, symbol: String) {
        self.id = id
        self.name = name
        self.symbol = symbol
    }

    init(_ category: CategoryDTO) {
        self.init(id: category.id, name: category.name, symbol: CategoryIcon.symbol(for: category.name))
    }
}
