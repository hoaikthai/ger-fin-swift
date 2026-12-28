import SwiftUI

struct ImportWarningsView: View {
    let model: ImportFlowModel

    var body: some View {
        List {
            ForEach(Array((model.preview?.warnings ?? []).enumerated()), id: \.offset) { _, warning in
                VStack(alignment: .leading, spacing: 4) {
                    Text(ImportText.warning(warning.code, currency: warning.currency))
                    if let place = warning.sourceId ?? warning.wallet {
                        Text(place)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("import.warning.row")
            }
        }
        .navigationTitle("import.section.warnings")
        .navigationBarTitleDisplayMode(.inline)
    }
}
