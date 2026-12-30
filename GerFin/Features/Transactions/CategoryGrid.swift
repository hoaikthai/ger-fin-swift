import SwiftUI

struct CategoryGrid: View {
    let categories: [CategoryOption]
    @Binding var selection: String?
    let onMore: () -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(categories) { category in
                let isSelected = category.id == selection
                Button {
                    selection = category.id
                } label: {
                    VStack(spacing: 4) {
                        Text(category.icon)
                            .font(.title3)
                            .accessibilityHidden(true)
                        Text(category.name)
                            .font(.caption)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                    }
                    .foregroundStyle(isSelected ? AppColors.primary : .primary)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .background(
                        isSelected ? AppColors.primary.opacity(0.15) : AppColors.fieldFill,
                        in: RoundedRectangle(cornerRadius: 12)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(isSelected ? AppColors.primary : .clear, lineWidth: 1.5)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("transaction.category.\(category.id)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
            Button(action: onMore) {
                VStack(spacing: 6) {
                    Image(systemName: "ellipsis")
                        .font(.title3)
                    Text("transactions.category.more")
                        .font(.caption)
                }
                .foregroundStyle(AppColors.primary)
                .frame(maxWidth: .infinity, minHeight: 64)
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(AppColors.primary, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                }
                .contentShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("transaction.category.more")
        }
    }
}
