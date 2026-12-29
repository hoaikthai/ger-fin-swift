struct CategoryGroup: Identifiable, Equatable {
    let parent: CategoryOption
    let children: [CategoryOption]

    var id: String { parent.id }
}
