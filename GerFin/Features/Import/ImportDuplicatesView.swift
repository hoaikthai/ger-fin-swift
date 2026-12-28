import SwiftUI

struct ImportDuplicatesView: View {
    let model: ImportFlowModel

    var body: some View {
        ImportChoiceListView(model: model, kind: .duplicates)
    }
}
