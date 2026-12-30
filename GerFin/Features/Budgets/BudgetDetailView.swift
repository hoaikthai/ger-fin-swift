import SwiftUI

struct BudgetDetailView: View {
    @State private var model: BudgetDetailModel
    @State private var showsForm = false
    @Environment(\.dismiss) private var dismiss
    private let form: (BudgetSeries?) -> BudgetFormView

    init(model: BudgetDetailModel, form: @escaping (BudgetSeries?) -> BudgetFormView) {
        _model = State(initialValue: model)
        self.form = form
    }

    var body: some View {
        List {
            if let message = model.errorMessage {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(AppColors.expense)
            }
            if let series = model.series, let progress = model.progress {
                Section { summary(series.latest, progress) }
                if let forecast = model.forecast, let projectedSpent = forecast.projectedSpent,
                    let projectedLeft = forecast.projectedLeft, projectedLeft < 0
                {
                    Section {
                        BudgetPaceWarning(
                            projectedSpent: projectedSpent, over: -projectedLeft, perDay: progress.perDay,
                            currency: progress.currency, approximate: progress.isApproximate)
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
                if let forecast = model.forecast {
                    Section {
                        BudgetForecastChart(
                            budget: series.latest, forecast: forecast, total: progress.total,
                            currency: progress.currency, isApproximate: progress.isApproximate
                        )
                        .padding(.vertical, 8)
                    } header: {
                        Text("budgets.detail.chart")
                    }
                    figures(forecast, progress)
                }
            }
        }
        .accessibilityIdentifier("budgets.detail")
        .navigationTitle(model.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsForm = true
                } label: {
                    Image(systemName: "pencil")
                }
                .accessibilityLabel(Text("budgets.form.edit"))
                .disabled(model.series == nil)
                .accessibilityIdentifier("budgets.detail.edit")
            }
        }
        .task { model.load() }
        .onChange(of: model.revision) {
            model.load()
            if model.series == nil { dismiss() }
        }
        .sheet(isPresented: $showsForm) { form(model.series) }
    }

    private func summary(_ budget: BudgetDTO, _ progress: BudgetProgress) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("budgets.detail.period \(periodTitle(budget)) \(periodRange(budget))")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("budgets.detail.spentOf \(amount(progress.spent, progress)) \(amount(progress.total, progress))")
                .font(.headline)
                .accessibilityIdentifier("budgets.detail.spent")
            ProgressView(value: progress.spentFraction)
                .tint(progress.isOverBudget ? AppColors.expense : AppColors.primary)
            HStack {
                if !progress.isOverBudget {
                    Text("budgets.detail.left \(amount(progress.left, progress))")
                        .font(.caption)
                }
                Spacer()
                BudgetStatusText(progress: progress, style: .header)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func figures(_ forecast: BudgetForecast, _ progress: BudgetProgress) -> some View {
        Section {
            if let average = forecast.averagePerDay {
                LabeledContent("budgets.detail.averagePerDay") {
                    Text(amount(average, progress))
                }
            }
            if let perDay = progress.perDay {
                LabeledContent {
                    Text(amount(perDay, progress))
                } label: {
                    Text("budgets.detail.advisedPerDay")
                    if progress.upcoming > 0 {
                        Text("budgets.detail.advisedNote \(amount(progress.upcoming, progress)) \(progress.daysLeft)")
                    } else {
                        Text("budgets.detail.advisedNoteNoBills \(progress.daysLeft)")
                    }
                }
            }
            if let projected = forecast.projectedSpent {
                LabeledContent("budgets.detail.projected") {
                    Text(amount(projected, progress))
                }
            }
            if let projectedLeft = forecast.projectedLeft {
                if projectedLeft < 0 {
                    Text("budgets.detail.projectedOver \(amount(-projectedLeft, progress))")
                        .foregroundStyle(AppColors.expense)
                } else {
                    Text("budgets.detail.projectedLeft \(amount(projectedLeft, progress))")
                        .foregroundStyle(AppColors.primary)
                }
            }
            if progress.upcoming > 0 {
                LabeledContent("budgets.detail.recurringDue") {
                    Text(amount(progress.upcoming, progress))
                }
            }
        }
        .font(.subheadline)
    }

    private func amount(_ value: Decimal, _ progress: BudgetProgress) -> String {
        Formatters.currency(value, code: progress.currency, approximate: progress.isApproximate)
    }

    private func periodTitle(_ budget: BudgetDTO) -> String {
        switch BudgetPeriodType(rawValue: budget.periodType) {
        case .monthly: String(localized: "budgets.type.monthly")
        case .yearly: String(localized: "budgets.type.yearly")
        case .custom, nil: String(localized: "budgets.type.custom")
        }
    }

    private func periodRange(_ budget: BudgetDTO) -> String {
        let style = Date.IntervalFormatStyle(
            date: .abbreviated, time: .omitted, locale: Locale(identifier: "en_US"),
            timeZone: BudgetPeriod.utc.timeZone)
        return (budget.periodStart..<budget.periodEnd).formatted(style)
    }
}
