import SwiftUI

struct BudgetListView: View {
    @State private var model: BudgetListModel
    @State private var showsForm = false
    private let form: (BudgetSeries?) -> BudgetFormView
    private let detail: (String) -> BudgetDetailView

    init(
        model: BudgetListModel, form: @escaping (BudgetSeries?) -> BudgetFormView,
        detail: @escaping (String) -> BudgetDetailView
    ) {
        _model = State(initialValue: model)
        self.form = form
        self.detail = detail
    }

    var body: some View {
        Group {
            if model.isEmpty, model.errorMessage == nil {
                ContentUnavailableView {
                    Label("budgets.empty", systemImage: "wallet.bifold")
                } actions: {
                    Button("budgets.add") { showsForm = true }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                List {
                    if let message = model.errorMessage {
                        Text(message)
                            .font(.subheadline)
                            .foregroundStyle(AppColors.expense)
                    }
                    ForEach(model.sections) { section in
                        Section {
                            ForEach(section.rows) { row in BudgetRow(item: row) }
                        } header: {
                            Text(section.kind.title)
                        }
                    }
                }
            }
        }
        .navigationTitle("budgets.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsForm = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(Text("budgets.add"))
                .accessibilityIdentifier("budgets.add")
            }
        }
        .navigationDestination(for: String.self) { detail($0) }
        .onAppear { model.appear() }
        .onDisappear { model.disappear() }
        .onChange(of: model.revision) { model.revisionChanged() }
        .sheet(isPresented: $showsForm) { form(nil) }
    }
}

extension BudgetSectionKind {
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .overall: "budgets.section.overall"
        case .monthly: "budgets.section.monthly"
        case .yearly: "budgets.section.yearly"
        case .custom: "budgets.section.custom"
        case .ended: "budgets.section.ended"
        }
    }
}

private struct BudgetRow: View {
    let item: BudgetRowItem

    var body: some View {
        NavigationLink(value: item.series.id) {
            VStack(alignment: .leading, spacing: 6) {
                Text(item.name)
                    .font(.subheadline.weight(.medium))
                if let progress = item.progress {
                    ProgressView(value: progress.spentFraction)
                        .tint(progress.isOverBudget ? AppColors.expense : AppColors.primary)
                    Text(
                        "budgets.leftOf \(Formatters.currency(progress.left, code: progress.currency, approximate: progress.isApproximate)) \(Formatters.currency(progress.total, code: progress.currency, approximate: progress.isApproximate))"
                    )
                    .font(.caption)
                    BudgetStatusText(progress: progress)
                    if progress.upcoming > 0 {
                        Text(
                            "budgets.recurringDue \(Formatters.currency(progress.upcoming, code: progress.currency, approximate: progress.isApproximate))"
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                } else if item.series.status == .renewing {
                    Text("budgets.renewing")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(endText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("budgets.row.\(item.series.id)")
    }

    private var endText: LocalizedStringKey {
        let date = item.series.latest.periodEnd.formatted(
            Date.FormatStyle(
                date: .abbreviated, time: .omitted,
                timeZone: BudgetPeriod.utc.timeZone))
        return item.series.status == .ended ? "budgets.endedOn \(date)" : "budgets.ends \(date)"
    }
}
