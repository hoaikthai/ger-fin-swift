import SwiftUI

struct MonthPickerSheet: View {
    let model: TransactionListModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.calendar) private var calendar
    @State private var year: Int

    init(model: TransactionListModel) {
        self.model = model
        _year = State(initialValue: Calendar.current.component(.year, from: model.month))
    }

    private var years: ClosedRange<Int> {
        MonthGrid.years(oldest: model.oldestMonth, now: model.currentMonth, calendar: calendar)
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        VStack(spacing: 18) {
            header
            yearRow
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(1...12, id: \.self) { month in
                    monthButton(month)
                }
            }
            Button {
                pick(model.currentMonth)
            } label: {
                Text("transactions.monthPicker.thisMonth")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.bordered)
            .tint(AppColors.primary)
            .accessibilityIdentifier("transactions.monthPicker.thisMonth")
        }
        .padding(20)
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([.medium])
    }

    private var header: some View {
        HStack {
            Text("transactions.monthPicker.title")
                .font(.title3.weight(.semibold))
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
            .accessibilityLabel(Text("common.close"))
        }
    }

    private var yearRow: some View {
        HStack {
            Button {
                year -= 1
            } label: {
                Image(systemName: "chevron.left")
            }
            .disabled(year <= years.lowerBound)
            .accessibilityLabel(Text("transactions.monthPicker.previousYear"))
            .accessibilityIdentifier("transactions.monthPicker.previousYear")
            Spacer()
            Text(String(year))
                .font(.headline)
            Spacer()
            Button {
                year += 1
            } label: {
                Image(systemName: "chevron.right")
            }
            .disabled(year >= years.upperBound)
            .accessibilityLabel(Text("transactions.monthPicker.nextYear"))
            .accessibilityIdentifier("transactions.monthPicker.nextYear")
        }
        .buttonStyle(.borderless)
    }

    private func monthButton(_ month: Int) -> some View {
        let selectable = MonthGrid.isSelectable(
            year: year, month: month, now: model.currentMonth, calendar: calendar)
        let viewed = isViewed(month)
        let current = isCurrent(month)
        return Button {
            pick(date(month))
        } label: {
            VStack(spacing: 4) {
                Text(calendar.shortMonthSymbols[month - 1])
                    .font(.body.weight(viewed ? .bold : .regular))
                    .foregroundStyle(viewed ? AppColors.primary : Color.primary)
                Circle()
                    .fill(current ? AppColors.primary : Color.clear)
                    .frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(viewed ? AppColors.primary.opacity(0.15) : AppColors.fieldFill)
            )
            .overlay {
                if viewed {
                    RoundedRectangle(cornerRadius: 12).strokeBorder(AppColors.primary, lineWidth: 2)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!selectable)
        .opacity(selectable ? 1 : 0.35)
        .accessibilityIdentifier("transactions.monthPicker.month.\(month)")
    }

    private func date(_ month: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? model.month
    }

    private func isViewed(_ month: Int) -> Bool {
        let parts = calendar.dateComponents([.year, .month], from: model.month)
        return parts.year == year && parts.month == month
    }

    private func isCurrent(_ month: Int) -> Bool {
        let parts = calendar.dateComponents([.year, .month], from: model.currentMonth)
        return parts.year == year && parts.month == month
    }

    private func pick(_ month: Date) {
        model.show(month: month)
        dismiss()
    }
}
