import SwiftUI

struct SettingsView: View {
    @State private var model: SettingsModel
    private let importFlow: () -> ImportSourceListView

    init(model: SettingsModel, importFlow: @escaping () -> ImportSourceListView) {
        _model = State(initialValue: model)
        self.importFlow = importFlow
    }

    var body: some View {
        Form {
            Section {
                Picker(
                    "settings.baseCurrency",
                    selection: Binding(
                        get: { model.baseCurrency },
                        set: { model.setBaseCurrency($0) }
                    )
                ) {
                    ForEach(model.currencies, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.navigationLink)
                .accessibilityIdentifier("settings.baseCurrency")

                Picker(
                    "settings.defaultAccount",
                    selection: Binding(
                        get: { model.defaultAccountId },
                        set: { model.setDefaultAccount($0) }
                    )
                ) {
                    Text("settings.defaultAccount.lastUsed").tag(String?.none)
                    ForEach(model.accounts, id: \.id) { Text($0.name).tag(Optional($0.id)) }
                }
                .pickerStyle(.navigationLink)
                .accessibilityIdentifier("settings.defaultAccount")

                Picker(
                    "settings.firstWeekday",
                    selection: Binding(
                        get: { model.firstWeekday },
                        set: { model.setFirstWeekday($0) }
                    )
                ) {
                    Text(model.phoneChoiceLabel).tag(0)
                    ForEach(model.weekdayChoices, id: \.self) { Text(model.dayName($0)).tag($0) }
                }
                .pickerStyle(.navigationLink)
                .accessibilityIdentifier("settings.firstWeekday")
            } header: {
                Text("settings.general")
            } footer: {
                if !model.isAvailable { Text("settings.unavailable") }
            }
            .disabled(!model.isAvailable)

            Section {
                NavigationLink {
                    importFlow()
                } label: {
                    Text("import.title")
                }
                .accessibilityIdentifier("settings.import")
            }
        }
        .navigationTitle("settings.title")
        .navigationBarTitleDisplayMode(.inline)
        .alert(
            Text(model.errorMessage ?? ""),
            isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.dismissError() } }
            )
        ) {
            Button("common.dismiss", role: .cancel) {}
        }
        .onAppear { model.load() }
        .onChange(of: model.revision) { model.load() }
    }
}
