import SwiftUI

struct ReportCategoryView: View {
    @State private var model: ReportCategoryModel
    @State private var route: TransactionSheetRoute?
    private let screens: TransactionScreens

    init(model: ReportCategoryModel, screens: TransactionScreens) {
        _model = State(initialValue: model)
        self.screens = screens
    }

    private var calendar: Calendar { model.calendar }
    private var isIncome: Bool { model.selection.type == .income }
    private var period: ReportPeriod { model.selection.period }
    private var periodTitle: String { period.title(calendar: calendar, locale: .current) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let message = model.errorMessage {
                    ErrorBanner(message: message, onDismiss: { model.dismissError() })
                }
                if let detail = model.detail {
                    summary(detail)
                    if !detail.subcategories.isEmpty {
                        ReportSubcategoryCard(
                            rows: detail.subcategories, parentTotal: detail.row.total, currency: model.baseCurrency,
                            color: AppColors.primary)
                    }
                    trend(detail.trend)
                    largest(detail)
                } else if model.isLoaded && model.errorMessage == nil {
                    Text("reports.detail.empty")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 32)
                        .accessibilityIdentifier("reports.detail.empty")
                }
            }
            .padding(16)
            .padding(.bottom, 72)
        }
        .background(AppColors.background)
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

    private func summary(_ detail: ReportCategoryDetail) -> some View {
        let share = detail.row.share.formatted(.percent.precision(.fractionLength(0)))
        return VStack(alignment: .leading, spacing: 6) {
            Text(periodTitle)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(Formatters.currency(detail.row.total, code: model.baseCurrency))
                .font(.title.bold())
                .accessibilityIdentifier("reports.detail.total")
            Group {
                if isIncome {
                    Text("reports.detail.summary.income \(share) \(detail.count)")
                } else {
                    Text("reports.detail.summary \(share) \(detail.count)")
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            ReportChangeText(
                change: detail.row.change, comparison: ReportChangeText.comparisonName(period, calendar: calendar),
                isIncome: isIncome
            )
            .font(.subheadline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("reports.detail.summary")
    }

    private func trend(_ trend: ReportTrend) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                trendTitle(trend)
                    .font(.headline)
                Spacer()
                if let average = trend.average {
                    Text("reports.detail.avg \(Formatters.currency(average, code: model.baseCurrency))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            ReportTrendChart(
                trend: trend, calendar: calendar, currency: model.baseCurrency,
                title: isIncome ? "reports.trend.income" : "reports.trend.spending")
        }
        .cardStyle()
        .accessibilityIdentifier("reports.detail.trend")
    }

    private func trendTitle(_ trend: ReportTrend) -> Text {
        let count = trend.bars.count
        switch trend.unit {
        case .day: return Text("reports.detail.trend.day \(count)")
        case .week: return Text("reports.detail.trend.week \(count)")
        case .month: return Text("reports.detail.trend.month \(count)")
        case .quarter: return Text("reports.detail.trend.quarter \(count)")
        }
    }

    private func largest(_ detail: ReportCategoryDetail) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("reports.detail.largest \(periodTitle)")
                    .font(.headline)
                Spacer()
                NavigationLink(value: ReportsRoute.transactions(model.selection)) {
                    Text("reports.detail.seeAll")
                        .font(.subheadline)
                        .foregroundStyle(AppColors.primary)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("reports.detail.seeAll")
            }
            VStack(spacing: 8) {
                ForEach(Array(detail.largest.enumerated()), id: \.element.id) { index, tx in
                    if let item = model.items[tx.id] {
                        if index > 0 { Divider() }
                        Button {
                            route = .edit(item.id)
                        } label: {
                            TransactionRow(item: item)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("reports.detail.tx.\(item.id)")
                    }
                }
            }
            .cardStyle()
        }
    }
}
