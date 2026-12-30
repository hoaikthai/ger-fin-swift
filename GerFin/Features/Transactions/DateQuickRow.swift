import SwiftUI

struct DateQuickRow: View {
    @Binding var date: Date
    let latestDate: Date
    let now: Date
    @State private var showsPicker = false

    private var choice: DateChoice {
        DateChoice.of(date, now: now, calendar: .current)
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                label
                Spacer(minLength: 8)
                todayChip
                yesterdayChip
                otherChip
            }
            VStack(alignment: .leading, spacing: 4) {
                label
                HStack(spacing: 8) {
                    todayChip
                    yesterdayChip
                    otherChip
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                label
                HStack(spacing: 8) {
                    todayChip
                    yesterdayChip
                }
                otherChip
            }
        }
        .sheet(isPresented: $showsPicker) {
            NavigationStack {
                DatePicker("transactions.date.pick", selection: $date, in: ...latestDate, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .padding()
                    .navigationTitle("transactions.date.pick")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("transactions.date.done") { showsPicker = false }
                                .accessibilityIdentifier("transaction.date.done")
                        }
                    }
            }
            .presentationDetents([.medium])
        }
    }

    private var label: some View {
        Text("transactions.date")
            .font(.subheadline.weight(.semibold))
    }

    private var todayChip: some View {
        chip("transactions.date.today", isSelected: choice == .today, identifier: "transaction.date.today") {
            select(daysAgo: 0)
        }
    }

    private var yesterdayChip: some View {
        chip("transactions.date.yesterday", isSelected: choice == .yesterday, identifier: "transaction.date.yesterday") {
            select(daysAgo: 1)
        }
    }

    private var otherChip: some View {
        Button {
            showsPicker = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "calendar")
                if choice == .other {
                    Text(Formatters.date(date))
                } else {
                    Text("transactions.date.other")
                }
            }
            .modifier(ChipStyle(isSelected: choice == .other))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(otherLabel)
        .accessibilityIdentifier("transaction.date.other")
        .accessibilityAddTraits(choice == .other ? .isSelected : [])
    }

    private var otherLabel: Text {
        choice == .other
            ? Text("transactions.date.otherSelected \(Formatters.date(date))")
            : Text("transactions.date.other")
    }

    private func select(daysAgo: Int) {
        date = DateChoice.date(daysAgo: daysAgo, keeping: date, now: min(now, latestDate), calendar: .current)
    }

    private func chip(_ title: LocalizedStringKey, isSelected: Bool, identifier: String, action: @escaping () -> Void)
        -> some View
    {
        Button(action: action) {
            Text(title).modifier(ChipStyle(isSelected: isSelected))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct ChipStyle: ViewModifier {
    let isSelected: Bool

    func body(content: Content) -> some View {
        content
            .font(.subheadline)
            .lineLimit(1)
            .foregroundStyle(isSelected ? AppColors.primary : .primary)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(
                isSelected ? AppColors.primary.opacity(0.15) : AppColors.fieldFill,
                in: Capsule()
            )
            .overlay {
                Capsule().stroke(isSelected ? AppColors.primary : .clear, lineWidth: 1.5)
            }
            .frame(minHeight: 44)
            .contentShape(Capsule())
    }
}
