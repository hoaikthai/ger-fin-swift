import SwiftUI

struct CategoryGrid: View {
    let categories: [CategoryOption]
    @Binding var selection: String?

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 8)], spacing: 8) {
            ForEach(categories) { category in
                let isSelected = category.id == selection
                Button {
                    selection = category.id
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: category.symbol)
                            .font(.title3)
                            .accessibilityHidden(true)
                        Text(category.name)
                            .font(.caption)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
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
        }
    }
}
