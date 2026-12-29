import SwiftUI

struct EventFormView: View {
    @State private var model: EventFormModel
    @State private var confirmsDelete = false
    @State private var picksIcon = false
    @Environment(\.dismiss) private var dismiss

    init(model: EventFormModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        picksIcon = true
                    } label: {
                        LabeledContent("events.icon") {
                            Text(model.icon)
                                .font(.largeTitle)
                        }
                    }
                    .accessibilityIdentifier("event.icon")
                }
                Section {
                    TextField("events.name", text: $model.name)
                        .accessibilityIdentifier("event.name")
                    if let nameError = model.nameError {
                        Text(nameError)
                            .font(.footnote)
                            .foregroundStyle(AppColors.expense)
                    }
                }
                Section {
                    Toggle("events.hasDates", isOn: $model.hasDates)
                        .accessibilityIdentifier("event.hasDates")
                    if model.hasDates {
                        DatePicker("events.startDate", selection: $model.startDate, displayedComponents: .date)
                            .accessibilityIdentifier("event.startDate")
                        DatePicker("events.endDate", selection: $model.endDate, displayedComponents: .date)
                            .accessibilityIdentifier("event.endDate")
                        if let dateError = model.dateError {
                            Text(dateError)
                                .font(.footnote)
                                .foregroundStyle(AppColors.expense)
                        }
                    }
                }
                Section {
                    Toggle("events.archived", isOn: $model.isArchived)
                        .accessibilityIdentifier("event.archived")
                }
                if model.isEditing {
                    Section {
                        Button("events.delete", role: .destructive) { confirmsDelete = true }
                            .accessibilityIdentifier("event.delete")
                            .confirmationDialog(
                                Text("events.delete.confirm \(model.unlinkCount)"), isPresented: $confirmsDelete,
                                titleVisibility: .visible
                            ) {
                                Button("events.delete", role: .destructive) { close(if: model.delete()) }
                                    .accessibilityIdentifier("event.deleteConfirm")
                            }
                    }
                }
            }
            .navigationTitle(model.isEditing ? "events.edit" : "events.new")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("transactions.cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("transactions.save") { close(if: model.save()) }
                        .disabled(!model.canSave)
                        .accessibilityIdentifier("event.save")
                }
            }
            .alert(
                Text(model.errorMessage ?? ""),
                isPresented: Binding(
                    get: { model.errorMessage != nil },
                    set: { if !$0 { model.dismissError() } }
                )
            ) {
                Button("common.dismiss", role: .cancel) {}
            }
        }
        .sheet(isPresented: $picksIcon) {
            EmojiPicker(current: model.icon) { model.pickIcon($0) }
        }
    }

    private func close(if closes: Bool) {
        if closes { dismiss() }
    }
}
