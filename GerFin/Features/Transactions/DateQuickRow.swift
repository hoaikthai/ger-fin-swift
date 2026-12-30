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
        HStack(spacing: 8) {
            Text("transactions.date")
                .font(.subheadline.weight(.semibold))
            Spacer(minLength: 8)
            chip("transactions.date.today", isSelected: choice == .today, identifier: "transaction.date.today") {
                select(.today)
            }
            chip("transactions.date.yesterday", isSelected: choice == .yesterday, identifier: "transaction.date.yesterday") {
                select(.yesterday)
            }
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
            .accessibilityIdentifier("transaction.date.other")
            .accessibilityAddTraits(choice == .other ? .isSelected : [])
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

    private func select(_ target: DateChoice) {
        date = DateChoice.date(for: target, keeping: date, now: min(now, latestDate), calendar: .current)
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
