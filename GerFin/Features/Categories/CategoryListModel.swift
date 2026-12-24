import Foundation
import Observation

@MainActor
@Observable
final class CategoryListModel {
    var type: TransactionType = .expense {
        didSet { if type != oldValue { reload() } }
    }
    private(set) var visible: [CategoryRowItem] = []
    private(set) var hidden: [CategoryRowItem] = []
    private(set) var errorMessage: String?

    @ObservationIgnored private let reader: LocalReader

    init(reader: LocalReader) {
        self.reader = reader
    }

    var revision: Int { reader.revision }

    func reload() {
        do {
            let hiddenIds = try reader.hiddenCategoryIds()
            let statuses = try reader.rowStatuses()
            let categories = try reader.all(CategoryDTO.self)
                .filter { $0.type == type.rawValue && !$0.isTransferCategory }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            let ids = Set(categories.map(\.id))
            let childrenByParent = Dictionary(
                grouping: categories.filter { $0.parentId.map(ids.contains) ?? false },
                by: { $0.parentId ?? "" })
            let topLevel = categories.filter { !($0.parentId.map(ids.contains) ?? false) }

            func item(_ category: CategoryDTO) -> CategoryRowItem {
                CategoryRowItem(
                    id: category.id, name: category.name,
                    symbol: CategoryIcon.symbol(for: category.name),
                    isDefault: category.isDefault,
                    isChild: category.parentId.map(ids.contains) ?? false,
                    isHidden: hiddenIds.contains(category.id), status: statuses[category.id])
            }

            var visibleRows: [CategoryRowItem] = []
            var hiddenRows: [CategoryRowItem] = []
            for parent in topLevel {
                let children = childrenByParent[parent.id, default: []]
                let visibleChildren = children.filter { !hiddenIds.contains($0.id) }
                if !hiddenIds.contains(parent.id) || !visibleChildren.isEmpty {
                    visibleRows.append(item(parent))
                    visibleRows.append(contentsOf: visibleChildren.map(item))
                }
                if hiddenIds.contains(parent.id) {
                    hiddenRows.append(item(parent))
                    hiddenRows.append(contentsOf: children.filter { hiddenIds.contains($0.id) }.map(item))
                }
            }
            let hiddenIdsInRows = Set(hiddenRows.map(\.id))
            hiddenRows.append(
                contentsOf:
                    categories
                    .filter { hiddenIds.contains($0.id) && !hiddenIdsInRows.contains($0.id) }
                    .map(item))
            visible = visibleRows
            hidden = hiddenRows
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    func dismissError() {
        errorMessage = nil
    }
}
