import Foundation

struct CategoryOption: Identifiable, Equatable {
    let id: String
    let name: String
    let icon: String
    let uses: Int

    init(id: String, name: String, icon: String, uses: Int = 0) {
        self.id = id
        self.name = name
        self.icon = icon
        self.uses = uses
    }

    init(_ category: CategoryDTO, uses: Int = 0) {
        self.init(id: category.id, name: category.name, icon: EmojiIcon.category(category), uses: uses)
    }
}
