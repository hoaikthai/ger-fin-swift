import SwiftUI

struct CategoryPickerSheet: View {
    let groups: [CategoryGroup]
    @Binding var selection: String?
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    private var visibleGroups: [CategoryGroup] { CategorySuggestions.filter(groups, query: query) }

    var body: some View {
        NavigationStack {
            List {
                ForEach(visibleGroups) { group in
                    Section {
                        row(group.parent, isParent: true, childCount: group.children.count)
                        ForEach(group.children) { child in
                            row(child, isParent: false, childCount: 0)
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: Text("transactions.category.search"))
            .navigationTitle("transactions.category.all")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("transactions.cancel") { dismiss() }
                }
            }
        }
    }

    private func row(_ option: CategoryOption, isParent: Bool, childCount: Int) -> some View {
        Button {
            selection = option.id
            dismiss()
        } label: {
            HStack(spacing: 12) {
                Text(option.icon)
                    .font(isParent ? .body : .callout)
                    .frame(width: isParent ? 32 : 28, height: isParent ? 32 : 28)
                    .background(AppColors.fieldFill, in: Circle())
                    .accessibilityHidden(true)
                Text(option.name)
                    .fontWeight(isParent ? .bold : .regular)
                    .foregroundStyle(.primary)
                Spacer()
                if option.id == selection {
                    Image(systemName: "checkmark")
                        .foregroundStyle(AppColors.primary)
                } else if isParent && childCount > 0 {
                    Text(childCount, format: .number)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.leading, isParent ? 0 : 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("transaction.categoryPicker.\(option.id)")
        .accessibilityAddTraits(option.id == selection ? .isSelected : [])
    }
}
