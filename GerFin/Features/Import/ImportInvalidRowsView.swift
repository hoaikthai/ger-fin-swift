import SwiftUI

struct ImportInvalidRowsView: View {
    let model: ImportFlowModel

    var body: some View {
        List {
            ForEach(model.preview?.invalidRows ?? []) { row in
                LabeledContent(row.sourceId, value: ImportText.reason(row.reason))
                    .accessibilityIdentifier("import.invalid.row")
            }
        }
        .navigationTitle("import.section.invalid")
        .navigationBarTitleDisplayMode(.inline)
    }
}
