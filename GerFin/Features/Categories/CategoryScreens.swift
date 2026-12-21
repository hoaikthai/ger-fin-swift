import SwiftUI

@MainActor
struct CategoryScreens {
    let reader: LocalReader
    let categories: CategoryRepository
    let settings: SettingsRepository

    func sheet(_ route: CategorySheetRoute) -> CategorySheet {
        CategorySheet(route: route, reader: reader, categories: categories, settings: settings)
    }

    func list() -> CategoryListView {
        CategoryListView(model: CategoryListModel(reader: reader), sheet: sheet)
    }
}
