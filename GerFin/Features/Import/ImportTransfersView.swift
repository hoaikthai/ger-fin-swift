import SwiftUI

struct ImportTransfersView: View {
    let model: ImportFlowModel

    var body: some View {
        List {
            if let transfers = model.preview?.transfers {
                Section {
                    Text("import.transfers.same \(transfers.sameCurrencyPairs)")
                    Text("import.transfers.fees \(transfers.fees)")
                }
                if !transfers.crossCurrencyPairs.isEmpty {
                    Section("import.transfers.cross") {
                        ForEach(transfers.crossCurrencyPairs) { pair in
                            pairRow(pair)
                        }
                    }
                }
                Section {
                    NavigationLink {
                        ImportChoiceListView(model: model, kind: .unpaired)
                    } label: {
                        LabeledContent("import.transfers.unpaired", value: transfers.unpairedLegs.count, format: .number)
                    }
                    .accessibilityIdentifier("import.transfers.unpaired")
                }
            }
        }
        .navigationTitle("import.section.transfers")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func pairRow(_ pair: ImportPreview.CrossCurrencyPair) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(pair.out.wallet)
                Image(systemName: "arrow.right")
                    .accessibilityHidden(true)
                Text(pair.in.wallet)
            }
            HStack {
                Text(Formatters.currency(pair.out.amount, code: pair.out.currency))
                Image(systemName: "arrow.right")
                    .accessibilityHidden(true)
                Text(Formatters.currency(pair.in.amount, code: pair.in.currency))
            }
            .font(.caption)
            Text("import.transfers.rate \(pair.impliedRate.formatted(.number.precision(.significantDigits(1...6))))")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("import.transfer.row")
    }
}
