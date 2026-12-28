import SwiftUI

struct ImportEventsView: View {
    let model: ImportFlowModel

    var body: some View {
        List {
            ForEach(model.preview?.events ?? []) { event in
                VStack(alignment: .leading, spacing: 4) {
                    LabeledContent(event.name, value: event.rowCount, format: .number)
                    Text(event.eventId == nil ? "import.event.create" : "import.event.matched")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("import.event.row")
            }
        }
        .navigationTitle("import.section.events")
        .navigationBarTitleDisplayMode(.inline)
    }
}
