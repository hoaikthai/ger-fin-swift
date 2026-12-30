import SwiftUI
import UniformTypeIdentifiers

struct ImportSourceListView: View {
    static let placeholderURL = URL(fileURLWithPath: "/moneylover.xlsx")
    static let contentTypes = [UTType(filenameExtension: "xlsx")].compactMap { $0 }

    @State private var model: ImportFlowModel
    @State private var detail: ImportDetail?
    @State private var isOnline = true
    @State private var picksFile = false
    @State private var lastURL: URL?
    @State private var finished: ImportResult?
    @Environment(\.dismiss) private var dismiss

    private let reader: LocalReader
    private let network: any NetworkMonitoring
    private let usesPicker: Bool

    init(model: ImportFlowModel, reader: LocalReader, network: any NetworkMonitoring, picksFile: Bool) {
        _model = State(initialValue: model)
        self.reader = reader
        self.network = network
        self.usesPicker = picksFile
    }

    var body: some View {
        content
            .toolbarVisibility(.hidden, for: .tabBar)
            .navigationTitle("import.title")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $detail) { destination($0) }
            .fileImporter(isPresented: $picksFile, allowedContentTypes: Self.contentTypes) { result in
                if case .success(let url) = result { open(url) }
            }
            .fullScreenCover(
                isPresented: Binding(get: { !model.canEdit }, set: { _ in }),
                onDismiss: { if finished != nil { dismiss() } }
            ) {
                commitContent
                    .interactiveDismissDisabled()
            }
            .onAppear { isOnline = network.isOnline }
            .onDisappear {
                if detail == nil, model.canEdit { model.cancel() }
            }
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .idle:
            sources
        case .failed(let message) where model.preview == nil:
            failure(message)
        case .reading:
            ImportProgressView(title: "import.reading")
        case .previewing where model.preview == nil:
            ImportProgressView(title: "import.previewing")
        default:
            if let preview = model.preview {
                ImportPreviewView(model: model, preview: preview, retry: retry) { detail = $0 }
            } else {
                ImportProgressView(title: "import.previewing")
            }
        }
    }

    private var sources: some View {
        List {
            Section {
                Button("import.source.moneyLover") { start() }
                    .disabled(!isOnline)
                    .accessibilityIdentifier("import.source.moneyLover")
            } footer: {
                if !isOnline { Text("import.offline") }
            }
        }
    }

    private func failure(_ message: String) -> some View {
        ContentUnavailableView {
            Label(message, systemImage: "exclamationmark.triangle")
        } actions: {
            Button("import.retry") { retry() }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("import.retry")
            Button("import.cancel") { model.cancel() }
                .accessibilityIdentifier("import.cancel")
        }
    }

    @ViewBuilder private var commitContent: some View {
        if let result = finished ?? doneResult {
            ImportResultView(result: result) {
                finished = result
                model.cancel()
            }
        } else {
            ImportProgressView(title: "import.committing")
        }
    }

    private var doneResult: ImportResult? {
        if case .done(let result) = model.phase { result } else { nil }
    }

    @ViewBuilder private func destination(_ detail: ImportDetail) -> some View {
        switch detail {
        case .wallets: ImportWalletsView(model: model, reader: reader)
        case .categories: ImportCategoriesView(model: model, reader: reader)
        case .events: ImportEventsView(model: model)
        case .transfers: ImportTransfersView(model: model)
        case .duplicates: ImportDuplicatesView(model: model)
        case .invalid: ImportInvalidRowsView(model: model)
        case .warnings: ImportWarningsView(model: model)
        }
    }

    private func start() {
        if usesPicker {
            picksFile = true
        } else {
            open(Self.placeholderURL)
        }
    }

    private func open(_ url: URL) {
        lastURL = url
        model.open(url)
    }

    private func retry() {
        model.retry()
        if case .failed = model.phase, let lastURL { open(lastURL) }
    }
}
