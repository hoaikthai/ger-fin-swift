import Foundation

struct CategoryOption: Identifiable, Equatable {
    let id: String
    let name: String
    let icon: String

    init(id: String, name: String, icon: String) {
        self.id = id
        self.name = name
        self.icon = icon
    }

    init(_ category: CategoryDTO) {
        self.init(id: category.id, name: category.name, icon: EmojiIcon.category(category))
    }
}
