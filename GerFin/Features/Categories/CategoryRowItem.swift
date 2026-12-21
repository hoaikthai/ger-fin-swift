struct CategoryRowItem: Identifiable, Equatable {
    let id: String
    let name: String
    let symbol: String
    let isDefault: Bool
    let isChild: Bool
    let isHidden: Bool
    let status: RowSyncStatus?
}
