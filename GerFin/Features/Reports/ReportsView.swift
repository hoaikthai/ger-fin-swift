import SwiftUI

struct ReportsView: View {
    @State private var model: ReportsModel

    init(model: ReportsModel) {
        _model = State(initialValue: model)
    }

    private var isIncome: Bool { model.type == .income }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let message = model.errorMessage {
                    ErrorBanner(message: message, onDismiss: { model.dismissError() })
                }
                Picker("reports.type", selection: $model.type) {
                    Text("reports.type.spending").tag(TransactionType.expense)
                    Text("reports.type.income").tag(TransactionType.income)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("reports.type")

                ReportPeriodBar(
                    title: model.period.title(calendar: model.calendar, locale: .current),
                    canGoBack: model.period.start > model.oldestDate,
                    canGoNext: model.canShowNext,
                    onPrevious: { model.showPrevious() },
                    onNext: { model.showNext() },
                    onPick: {})

                if let overview = model.overview {
                    ReportBreakdownCard(model: model, overview: overview)
                    ReportTrendCard(model: model, overview: overview)
                    if !overview.movers.isEmpty {
                        ReportMoversCard(
                            movers: overview.movers,
                            comparison: ReportChangeText.comparisonName(model.period, calendar: model.calendar),
                            currency: model.baseCurrency, isIncome: isIncome)
                    }
                    footer(overview)
                }
            }
            .padding(16)
            .padding(.bottom, 72)
        }
        .background(AppColors.background)
        .navigationTitle("reports.title")
        .navigationBarTitleDisplayMode(.inline)
        .task { if model.overview == nil { model.load() } }
        .onChange(of: model.revision) { model.revisionChanged() }
    }

    private func footer(_ overview: ReportOverview) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if overview.isApproximate {
                Text("reports.approximate")
                    .accessibilityIdentifier("reports.approximate")
            }
            Text("reports.footnote \(model.baseCurrency)")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
}
