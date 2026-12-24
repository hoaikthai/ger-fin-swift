import SwiftUI

struct BudgetListView: View {
    @State private var model: BudgetListModel
    @State private var route: BudgetFormRoute?
    private let form: (BudgetSeries?) -> BudgetFormView

    init(model: BudgetListModel, form: @escaping (BudgetSeries?) -> BudgetFormView) {
        _model = State(initialValue: model)
        self.form = form
    }

    var body: some View {
        Group {
            if model.isEmpty, model.errorMessage == nil {
                ContentUnavailableView {
                    Label("budgets.empty", systemImage: "wallet.bifold")
                } actions: {
                    Button("budgets.add") { route = .new }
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
                            ForEach(section.rows) { row in BudgetRow(item: row) { route = .edit(row.series) } }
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
                    route = .new
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(Text("budgets.add"))
                .accessibilityIdentifier("budgets.add")
            }
        }
        .task { model.load() }
        .onChange(of: model.revision) { model.load() }
        .sheet(item: $route) { route in
            switch route {
            case .new: form(nil)
            case .edit(let series): form(series)
            }
        }
    }
}

private enum BudgetFormRoute: Identifiable {
    case new
    case edit(BudgetSeries)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let series): series.id
        }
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
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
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
                    status(progress)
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
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("budgets.row.\(item.series.id)")
    }

    @ViewBuilder
    private func status(_ progress: BudgetProgress) -> some View {
        if progress.isOverBudget {
            Text("budgets.overBy \(Formatters.currency(abs(progress.left), code: progress.currency, approximate: progress.isApproximate))")
                .font(.caption)
                .foregroundStyle(AppColors.expense)
        } else if let perDay = progress.perDay {
            Text(
                "budgets.perDay \(Formatters.currency(perDay, code: progress.currency, approximate: progress.isApproximate)) \(progress.daysLeft)"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        } else if progress.isCommittedToRecurring {
            Text("budgets.allCommitted")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            Text("budgets.nothingLeft")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var endText: LocalizedStringKey {
        let date = item.series.latest.periodEnd.formatted(
            Date.FormatStyle(
                date: .abbreviated, time: .omitted,
                timeZone: BudgetPeriod.utc.timeZone))
        return item.series.status == .ended ? "budgets.endedOn \(date)" : "budgets.ends \(date)"
    }
}
