import Foundation
import Testing

@testable import GerFin

@MainActor
struct CategoryFormModelTests {
    let store: LocalStore
    let repository: CategoryRepository
    let pizza = "\u{1F355}"
    let ramen = "\u{1F35C}"
    let plate = "\u{1F37D}\u{FE0F}"
    let car = "\u{1F697}"

    init() throws {
        store = try Fixtures.store()
        repository = CategoryRepository(store: store, writer: ChangeWriter(store: store), makeId: { "new-id" })
    }

    private func model(_ route: CategorySheetRoute, _ rows: [any SyncDTO] = [], settings: UserSettingsDTO? = Fixtures.settings()) throws
        -> CategoryFormModel
    {
        var all = rows
        if let settings { all.append(settings) }
        try Fixtures.seed(store, all)
        let model = CategoryFormModel(
            route: route, reader: LocalReader(store: store), categories: repository,
            settings: SettingsRepository(store: store, writer: ChangeWriter(store: store)))
        model.load()
        return model
    }

    private func payloads() throws -> [[String: JSONValue]] {
        try store.changes().map {
            guard case .object(let body) = try $0.payloadValue() else { return [:] }
            return body
        }
    }

    @Test func newCategoryDefaultsActiveAndRouteType() throws {
        let model = try model(.new(.income))

        #expect(model.type == .income)
        #expect(model.isActive)
        #expect(!model.isEditing)
        #expect(!model.isDefault)
        #expect(!model.isTypeLocked)
        #expect(!model.isParentLocked)
        #expect(!model.canDelete)
        #expect(!model.canSave)
        model.name = "Salary"
        model.pickIcon(pizza)
        #expect(model.canSave)
    }

    @Test func nameRequired() throws {
        let model = try model(.new(.expense))

        model.name = "   "
        #expect(model.nameError == String(localized: "categories.error.nameRequired"))
        #expect(!model.canSave)
        #expect(!model.save())
        #expect(try store.changes().isEmpty)
    }

    @Test func rejectsTooLongName() throws {
        let model = try model(.new(.expense))
        model.pickIcon(pizza)
        model.name = String(repeating: "a", count: 101)
        #expect(model.nameError == "Name must be 100 characters or fewer")
        #expect(!model.canSave)
        model.name = String(repeating: "a", count: 100)
        #expect(model.nameError == nil)
        #expect(model.canSave)
    }

    @Test func defaultCategoryOnlyActiveEditable() throws {
        let model = try model(.edit("d"), [Fixtures.category("d", name: "Groceries", isDefault: true)])

        #expect(model.isDefault)
        #expect(model.name == "Groceries")
        #expect(model.nameError == nil)
        #expect(model.isTypeLocked)
        #expect(model.isParentLocked)
        #expect(!model.canDelete)
        #expect(!model.showsInUseNote)
    }

    @Test func defaultCategoryCanSaveOnlyWhenSwitchChanged() throws {
        let model = try model(.edit("d"), [Fixtures.category("d", name: "Groceries", isDefault: true)])

        #expect(!model.canSave)
        model.isActive = false
        #expect(model.canSave)
        #expect(model.save())
        let changes = try payloads()
        #expect(changes.count == 1)
        #expect(changes[0]["hiddenCategoryIds"] == .array([.string("d")]))
    }

    @Test func typeLockedWhenInUse() throws {
        let model = try model(.edit("c"), [Fixtures.category("c"), Fixtures.transaction(category: "c")])

        #expect(model.isTypeLocked)
        #expect(!model.isParentLocked)
        model.type = .income
        #expect(model.type == .expense)
    }

    @Test func typeLockedWhenHasChildren() throws {
        let model = try model(.edit("c"), [Fixtures.category("c"), Fixtures.category("k", name: "Kid", parentId: "c")])

        #expect(model.isTypeLocked)
    }

    @Test func parentLockedWhenHasChildren() throws {
        let model = try model(.edit("c"), [Fixtures.category("c"), Fixtures.category("k", name: "Kid", parentId: "c")])

        #expect(model.isParentLocked)
    }

    @Test func parentOptionsTopLevelSameTypeNotSelf() throws {
        let model = try model(
            .edit("c"),
            [
                Fixtures.category("c", name: "Self"),
                Fixtures.category("b", name: "Bills"),
                Fixtures.category("a", name: "Auto", isDefault: true),
                Fixtures.category("h", name: "Hidden"),
                Fixtures.category("kid", name: "Kid", parentId: "b"),
                Fixtures.category("inc", name: "Salary", type: "income"),
                Fixtures.category("t1", name: TransactionRepository.outgoingTransferCategory, isDefault: true),
                Fixtures.category("t2", name: TransactionRepository.incomingTransferCategory, type: "income", isDefault: true),
                Fixtures.settings(hiddenCategoryIds: ["h"]),
            ], settings: nil)

        #expect(
            model.parentOptions == [
                ParentOption(id: "a", name: "Auto"), ParentOption(id: "b", name: "Bills"),
                ParentOption(id: "h", name: "Hidden"),
            ])
    }

    @Test func changingTypeClearsParent() throws {
        let model = try model(
            .new(.expense),
            [
                Fixtures.category("p", name: "Bills"),
                Fixtures.category("q", name: "Work", type: "income"),
            ])

        model.parentId = "p"
        model.type = .income

        #expect(model.parentId == nil)
        #expect(model.parentOptions == [ParentOption(id: "q", name: "Work")])
    }

    @Test func editSendsOnlyChangedFields() throws {
        let model = try model(.edit("c"), [Fixtures.category("c", name: "Food", icon: pizza), Fixtures.category("p", name: "Bills")])

        #expect(!model.canSave)
        model.name = "  Dining  "
        #expect(model.canSave)
        #expect(model.save())

        let changes = try payloads()
        #expect(changes.count == 1)
        #expect(changes[0]["name"] == .string("Dining"))
        #expect(changes[0]["parentId"] == nil)
        #expect(changes[0]["type"] == nil)
    }

    @Test func editParentToTopLevel() throws {
        let model = try model(.edit("c"), [Fixtures.category("c", parentId: "p", icon: pizza), Fixtures.category("p", name: "Bills")])

        #expect(model.parentId == "p")
        model.parentId = nil
        #expect(model.canSave)
        #expect(model.save())
        #expect(try payloads()[0]["parentId"] == .string(""))
    }

    @Test func savingWithSwitchOffHides() throws {
        let model = try model(.edit("c"), [Fixtures.category("c", icon: pizza)])

        model.isActive = false
        #expect(model.canSave)
        #expect(model.save())

        let changes = try payloads()
        #expect(changes.count == 1)
        #expect(changes[0]["hiddenCategoryIds"] == .array([.string("c")]))
    }

    @Test func savingWithSwitchOnUnhides() throws {
        let model = try model(.edit("c"), [Fixtures.category("c", icon: pizza)], settings: Fixtures.settings(hiddenCategoryIds: ["c"]))

        #expect(!model.isActive)
        model.isActive = true
        #expect(model.save())
        #expect(try payloads()[0]["hiddenCategoryIds"] == .array([]))
    }

    @Test func newCategorySavedHiddenQueuesCreateThenHide() throws {
        let model = try model(.new(.expense))

        model.name = "Gifts"
        model.pickIcon(pizza)
        model.isActive = false
        #expect(model.save())

        let changes = try payloads()
        #expect(changes.count == 2)
        #expect(changes[0]["name"] == .string("Gifts"))
        #expect(changes[1]["hiddenCategoryIds"] == .array([.string("new-id")]))
    }

    @Test func newActiveCategoryWritesNoSettings() throws {
        let model = try model(.new(.expense))

        model.name = "Gifts"
        model.pickIcon(pizza)
        #expect(model.save())

        #expect(try payloads().count == 1)
    }

    @Test func unchangedSwitchWritesNoSettings() throws {
        let model = try model(.edit("c"), [Fixtures.category("c", name: "Food", icon: pizza)])

        model.name = "Dining"
        #expect(model.save())

        let changes = try payloads()
        #expect(changes.count == 1)
        #expect(changes[0]["hiddenCategoryIds"] == nil)
    }

    @Test func activeUnavailableWithoutSettings() throws {
        let model = try model(.new(.expense), settings: nil)

        #expect(!model.isActiveAvailable)
    }

    @Test func activeAvailableWithSettings() throws {
        let model = try model(.new(.expense))

        #expect(model.isActiveAvailable)
    }

    @Test func switchOffWithoutSettingsReportsError() throws {
        let model = try model(.new(.expense), settings: nil)

        model.name = "Gifts"
        model.pickIcon(pizza)
        model.isActive = false
        #expect(!model.save())
        #expect(model.errorMessage == String(localized: "errors.unexpected"))
        model.dismissError()
        #expect(model.errorMessage == nil)
    }

    @Test func deleteOnlyWhenNotInUse() throws {
        let free = try model(.edit("c"), [Fixtures.category("c")])
        #expect(free.canDelete)
        #expect(!free.showsInUseNote)
        #expect(free.delete())
        #expect(try store.record(.category, id: "c")?.deletedLocally == true)
    }

    @Test func inUseShowsNote() throws {
        let model = try model(.edit("c"), [Fixtures.category("c"), Fixtures.recurring(category: "c")])

        #expect(model.showsInUseNote)
        #expect(!model.canDelete)
        #expect(!model.delete())
    }

    @Test func failedLoadKeepsLocks() throws {
        let model = try model(.edit("gone"))

        #expect(model.isTypeLocked)
        #expect(!model.canDelete)
        #expect(!model.canSave)
        #expect(model.errorMessage != nil)
    }

    @Test func newTopLevelRequiresIcon() throws {
        let model = try model(.new(.expense))

        model.name = "Pets"
        #expect(model.icon == nil)
        #expect(!model.canSave)
        #expect(model.iconError == "Choose an emoji")
        #expect(!model.save())

        model.pickIcon(pizza)
        #expect(model.icon == pizza)
        #expect(model.iconError == nil)
        #expect(model.canSave)
        #expect(model.save())
        let changes = try payloads()
        #expect(changes.count == 1)
        #expect(changes[0]["icon"] == .string(pizza))
        #expect(try store.record(.category, id: "new-id")?.decoded(CategoryDTO.self).icon == pizza)
    }

    @Test func newChildFollowsParentIconUntilPicked() throws {
        let model = try model(
            .new(.expense),
            [
                Fixtures.category("p", name: "Food", icon: plate),
                Fixtures.category("q", name: "Transport", icon: car),
                Fixtures.category("w", name: "Work", type: "income", icon: ramen),
            ])

        model.parentId = "p"
        #expect(model.icon == plate)
        model.parentId = "q"
        #expect(model.icon == car)
        model.parentId = nil
        #expect(model.icon == nil)

        model.parentId = "p"
        model.type = .income
        #expect(model.icon == nil)

        model.type = .expense
        model.pickIcon(pizza)
        model.parentId = "q"
        #expect(model.icon == pizza)
        model.type = .income
        #expect(model.icon == pizza)
    }

    @Test func newChildSavesParentIcon() throws {
        let model = try model(.new(.expense), [Fixtures.category("p", name: "Food", icon: plate)])

        model.name = "Snacks"
        model.parentId = "p"
        #expect(model.canSave)
        #expect(model.save())
        #expect(try payloads()[0]["icon"] == .string(plate))
    }

    @Test func editOwnCategoryChangesIcon() throws {
        let model = try model(.edit("c"), [Fixtures.category("c", name: "Food", icon: pizza)])

        #expect(model.icon == pizza)
        #expect(!model.canSave)
        model.pickIcon(ramen)
        #expect(model.icon == ramen)
        #expect(model.canSave)
        #expect(model.save())
        let changes = try payloads()
        #expect(changes.count == 1)
        #expect(changes[0]["icon"] == .string(ramen))
        #expect(changes[0]["name"] == nil)
    }

    @Test func defaultCategoryIconReadOnly() throws {
        let model = try model(.edit("d"), [Fixtures.category("d", name: "Groceries", isDefault: true, icon: plate)])

        #expect(model.icon == plate)
        #expect(model.iconError == nil)
        model.pickIcon(pizza)
        #expect(model.icon == plate)
        #expect(!model.canSave)
    }
}
