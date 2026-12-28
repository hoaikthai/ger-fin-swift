import SwiftUI

struct ImportPreviewView: View {
    let model: ImportFlowModel
    let preview: ImportPreview
    let retry: () -> Void
    let show: (ImportDetail) -> Void

    var body: some View {
        List {
            if case .failed(let message) = model.phase {
                Section {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                        .accessibilityIdentifier("import.notice")
                    Button("import.retry") { retry() }
                        .accessibilityIdentifier("import.retry")
                }
            } else if let notice = model.notice {
                Section {
                    Label(notice, systemImage: "info.circle")
                        .foregroundStyle(.orange)
                        .accessibilityIdentifier("import.notice")
                }
            }
            summary
            Section {
                link(.wallets, "import.section.wallets", count: preview.wallets.count)
                link(.categories, "import.section.categories", count: preview.categories.count)
                link(.events, "import.section.events", count: preview.events.count)
                link(
                    .transfers, "import.section.transfers",
                    count: preview.transfers.sameCurrencyPairs + preview.transfers.crossCurrencyPairs.count)
                link(.duplicates, "import.section.duplicates", count: preview.duplicates.count)
                link(.invalid, "import.section.invalid", count: preview.invalidRows.count)
                link(.warnings, "import.section.warnings", count: preview.warnings.count)
            }
        }
        .toolbar {
            if model.phase == .previewing || model.isDryRunPending {
                ToolbarItem(placement: .topBarTrailing) {
                    ProgressView()
                        .accessibilityLabel(Text("import.previewing"))
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                model.commit()
            } label: {
                Text("import.commit \(model.importCount)")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!model.canCommit)
            .padding()
            .accessibilityIdentifier("import.commit")
        }
    }

    private var summary: some View {
        Section("import.section.summary") {
            Text("import.summary.rows \(preview.summary.rowsToImport)")
            Text("import.summary.skipped \(preview.summary.skipped)")
            Text("import.summary.invalid \(preview.summary.invalid)")
            if let first = preview.summary.firstDate, let last = preview.summary.lastDate {
                Text("import.summary.range \(ImportText.day(first)) \(ImportText.day(last))")
            }
            ForEach(preview.summary.totals, id: \.currency) { total in
                VStack(alignment: .leading, spacing: 4) {
                    Text(total.currency)
                        .font(.headline)
                    LabeledContent("dashboard.income", value: Formatters.currency(total.income, code: total.currency))
                    LabeledContent("dashboard.expenses", value: Formatters.currency(total.expense, code: total.currency))
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func link(_ detail: ImportDetail, _ title: LocalizedStringKey, count: Int) -> some View {
        Button {
            show(detail)
        } label: {
            HStack {
                Text(title)
                Spacer()
                Text(count, format: .number)
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .foregroundStyle(.primary)
        .accessibilityIdentifier(detail.identifier)
    }
}
