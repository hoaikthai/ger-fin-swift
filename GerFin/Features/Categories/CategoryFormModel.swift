import Foundation
import Observation

struct ParentOption: Identifiable, Equatable {
    let id: String
    let name: String
}

@MainActor
@Observable
final class CategoryFormModel {
    private(set) var parentOptions: [ParentOption] = []
    private(set) var errorMessage: String?
    var name = ""
    var parentId: String?
    var isActive = true

    private var storedType: TransactionType
    private var pickedIcon: String?
    private var original: CategoryDTO?
    private var originalActive = true
    private var usage = CategoryUsage()
    private var hasSettings = false
    private var categories: [CategoryDTO] = []

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let repository: CategoryRepository
    @ObservationIgnored private let settings: SettingsRepository
    @ObservationIgnored private let editingId: String?

    init(route: CategorySheetRoute, reader: LocalReader, categories: CategoryRepository, settings: SettingsRepository) {
        self.reader = reader
        self.repository = categories
        self.settings = settings
        switch route {
        case .new(let type):
            editingId = nil
            storedType = type
        case .edit(let id):
            editingId = id
            storedType = .expense
        }
    }

    var type: TransactionType {
        get { storedType }
        set {
            guard !isTypeLocked, newValue != storedType else { return }
            storedType = newValue
            parentId = nil
            refreshParentOptions()
        }
    }

    var isEditing: Bool { editingId != nil }

    var isDefault: Bool { original?.isDefault ?? false }

    var isTypeLocked: Bool { isEditing && (original == nil || isDefault || usage.isInUse) }

    var isParentLocked: Bool { isEditing && (original == nil || isDefault || usage.children > 0) }

    var isActiveAvailable: Bool { hasSettings }

    var canDelete: Bool { original != nil && !isDefault && !usage.isInUse }

    var showsInUseNote: Bool { original != nil && !isDefault && usage.isInUse }

    var icon: String? {
        if let pickedIcon { return pickedIcon }
        if isEditing { return original?.icon }
        guard let parentId else { return nil }
        return categories.first { $0.id == parentId }?.icon
    }

    var iconError: String? {
        if isDefault || icon != nil { return nil }
        return String(localized: "categories.error.iconRequired")
    }

    var nameError: String? {
        if isDefault { return nil }
        if trimmedName.isEmpty { return String(localized: "categories.error.nameRequired") }
        return Validators.nameLengthError(trimmedName)
    }

    var canSave: Bool {
        guard nameError == nil, iconError == nil else { return false }
        guard isEditing else { return true }
        guard let original else { return false }
        if isActive != originalActive { return true }
        return !isDefault && edit(from: original) != nil
    }

    func load() {
        do {
            categories = try reader.all(CategoryDTO.self)
            let settingsRow = try reader.settings()
            hasSettings = settingsRow != nil
            if let editingId {
                guard let category = categories.first(where: { $0.id == editingId }) else {
                    errorMessage = String(localized: "categories.error.notFound")
                    return
                }
                let loadedUsage = try reader.categoryUsage(categoryId: editingId)
                let hidden = Set(settingsRow?.hiddenCategoryIds ?? [])
                name = category.name
                storedType = TransactionType(rawValue: category.type) ?? .expense
                parentId = category.parentId
                originalActive = !hidden.contains(editingId)
                isActive = originalActive
                usage = loadedUsage
                original = category
            }
            refreshParentOptions()
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    func pickIcon(_ emoji: String) {
        guard !isDefault, let value = EmojiRule.normalized(emoji) else { return }
        pickedIcon = value
    }

    func save() -> Bool {
        guard canSave else { return false }
        do {
            let id: String
            if let editingId {
                id = editingId
                if !isDefault, let original, let edit = edit(from: original) {
                    try repository.update(editingId, edit)
                }
            } else {
                guard let icon else { return false }
                id = try repository.create(name: trimmedName, type: type, parentId: parentId, icon: icon).id
            }
            if isActive != (isEditing ? originalActive : true) {
                try settings.setCategoryHidden(id, hidden: !isActive)
            }
            errorMessage = nil
            return true
        } catch let error as CategoryRepository.RepositoryError where error == .notFound {
            errorMessage = String(localized: "categories.error.notFound")
            return false
        } catch {
            errorMessage = String(localized: "errors.unexpected")
            return false
        }
    }

    func delete() -> Bool {
        guard canDelete, let editingId else { return false }
        do {
            try repository.delete(editingId)
            errorMessage = nil
            return true
        } catch {
            errorMessage = String(localized: "errors.unexpected")
            return false
        }
    }

    func dismissError() {
        errorMessage = nil
    }

    private var trimmedName: String { Self.trimmed(name) }

    private static func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func refreshParentOptions() {
        parentOptions =
            categories
            .filter { $0.parentId == nil && $0.type == storedType.rawValue && $0.id != editingId && !$0.isTransferCategory }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            .map { ParentOption(id: $0.id, name: $0.name) }
    }

    private func edit(from original: CategoryDTO) -> CategoryRepository.Edit? {
        var edit = CategoryRepository.Edit()
        if trimmedName != Self.trimmed(original.name) { edit.name = trimmedName }
        if !isTypeLocked, storedType.rawValue != original.type { edit.type = storedType }
        if !isParentLocked, parentId != original.parentId { edit.parentId = parentId ?? "" }
        if let pickedIcon, pickedIcon != original.icon { edit.icon = pickedIcon }
        return edit.name == nil && edit.type == nil && edit.parentId == nil && edit.icon == nil ? nil : edit
    }
}
