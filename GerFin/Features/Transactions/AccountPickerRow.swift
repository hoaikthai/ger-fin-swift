import SwiftUI

struct AccountPickerRow: View {
    let title: LocalizedStringKey
    let accounts: [AccountDTO]
    @Binding var selection: String?
    let identifier: String
    var showsPlaceholder = false

    private var selected: AccountDTO? {
        accounts.first { $0.id == selection }
    }

    var body: some View {
        Menu {
            Picker(title, selection: $selection) {
                if showsPlaceholder {
                    Text("transactions.selectAccount").tag(String?.none)
                }
                ForEach(accounts, id: \.id) { account in
                    Text(account.name).tag(Optional(account.id))
                }
            }
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let selected {
                        Text(selected.name)
                            .font(.body.weight(.bold))
                            .foregroundStyle(.primary)
                    } else {
                        Text("transactions.selectAccount")
                            .font(.body.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if let selected {
                    Text(selected.currency)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(AppColors.fieldFill, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .accessibilityIdentifier(identifier)
    }
}
