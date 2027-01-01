import SwiftUI

struct AccountChipsRow: View {
    let chips: [AccountChip]
    let selectedId: String?
    let onSelect: (String?) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                capsule(title: Text("transactions.allAccounts"), label: nil, id: nil, identifier: "transactions.accountChip.all")
                ForEach(chips) { chip in
                    capsule(
                        title: Text(verbatim: "\(chip.icon) \(chip.name)"), label: Text(verbatim: chip.name), id: chip.id,
                        identifier: "transactions.accountChip.\(chip.id)")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    private func capsule(title: Text, label: Text?, id: String?, identifier: String) -> some View {
        let isSelected = selectedId == id
        return Button {
            onSelect(id)
        } label: {
            title
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .background(isSelected ? AppColors.primary : Color(.tertiarySystemFill), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label ?? title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}
