import SwiftUI

struct ReportCategoryTransactionsView: View {
    @State private var model: ReportCategoryModel
    @State private var route: TransactionSheetRoute?
    private let screens: TransactionScreens

    init(model: ReportCategoryModel, screens: TransactionScreens) {
        _model = State(initialValue: model)
        self.screens = screens
    }

    private var sections: [DaySection] {
        let items = (model.detail?.all ?? []).compactMap { model.items[$0.id] }
        return DaySection.group(items, calendar: model.calendar)
    }

    var body: some View {
        List {
            if let message = model.errorMessage {
                Section {
                    ErrorBanner(message: message, onDismiss: { model.dismissError() })
                }
            }
            if model.detail != nil && sections.isEmpty {
                Text("reports.detail.empty")
                    .foregroundStyle(.secondary)
            }
            ForEach(sections) { section in
                Section {
                    ForEach(section.items) { item in
                        Button {
                            route = .edit(item.id)
                        } label: {
                            TransactionRow(item: item)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("reports.detail.tx.\(item.id)")
                    }
                } header: {
                    Text(section.id, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                        .textCase(nil)
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task { if model.detail == nil { model.load() } }
        .onChange(of: model.revision) { model.revisionChanged() }
        .sheet(item: $route) { screens.sheet($0) }
    }

    private var title: String {
        guard let row = model.detail?.row else { return "" }
        return "\(row.icon ?? EmojiIcon.categoryFallback) \(row.name)"
    }
}
