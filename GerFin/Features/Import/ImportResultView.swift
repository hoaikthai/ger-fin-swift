import SwiftUI

struct ImportResultView: View {
    let result: ImportResult
    let done: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("import.result.transactions \(result.transactionsCreated)")
                    Text("import.result.transfers \(result.transfersCreated)")
                    Text("import.result.accounts \(result.accountsCreated)")
                    Text("import.result.categories \(result.categoriesCreated)")
                    Text("import.result.events \(result.eventsCreated)")
                    Text("import.result.skipped \(result.skipped)")
                }
            }
            .navigationTitle("import.result.title")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                Button(action: done) {
                    Text("import.done")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding()
                .accessibilityIdentifier("import.done")
            }
        }
    }
}
