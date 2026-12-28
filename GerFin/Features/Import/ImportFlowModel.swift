import Foundation
import Observation

@MainActor
@Observable
final class ImportFlowModel {
    enum Phase: Equatable {
        case idle, reading, previewing, preview, committing
        case done(ImportResult)
        case failed(String)
    }

    nonisolated static let maxFileSize = 10 << 20
    nonisolated static let staleMessage = "Your data changed since the preview. Preview again."

    private(set) var phase: Phase = .idle
    private(set) var preview: ImportPreview?
    private(set) var decisions = ImportDecisions()
    private(set) var notice: String?
    private(set) var isDryRunPending = false
    private(set) var previewRevision = 0

    @ObservationIgnored private let api: any APIClient
    @ObservationIgnored private let reader: any ImportFileReading
    @ObservationIgnored private let source: String
    @ObservationIgnored private let timeZone: String
    @ObservationIgnored private let syncNow: @MainActor () async -> Void
    @ObservationIgnored private let debounce: Duration
    @ObservationIgnored private var file: Data?
    @ObservationIgnored private var filename = ""
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var debounceTask: Task<Void, Never>?
    @ObservationIgnored private var dryRunTask: Task<Void, Never>?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private var commitFailed = false
    @ObservationIgnored private var baselineDuplicateChoices: [String: DuplicateChoice] = [:]
    @ObservationIgnored private var baselineUnpairedChoices: [String: UnpairedChoice] = [:]
    @ObservationIgnored private var previewDuplicateChoices: [String: DuplicateChoice] = [:]
    @ObservationIgnored private var previewUnpairedChoices: [String: UnpairedChoice] = [:]

    init(
        api: any APIClient, reader: any ImportFileReading, source: String = "moneylover",
        timeZone: String = TimeZone.current.identifier, syncNow: @escaping @MainActor () async -> Void,
        debounce: Duration = .milliseconds(400)
    ) {
        self.api = api
        self.reader = reader
        self.source = source
        self.timeZone = timeZone
        self.syncNow = syncNow
        self.debounce = debounce
    }

    isolated deinit {
        debounceTask?.cancel()
        for task in tasks { task.cancel() }
    }

    var importCount: Int {
        guard let preview else { return 0 }
        var count = preview.summary.rowsToImport
        for entry in preview.duplicates {
            let choice = duplicateChoice(for: entry)
            guard choice != entry.choice else { continue }
            let rows = entry.pairRow == nil ? 1 : 2
            count += choice == .addSeparate ? rows : -rows
        }
        for leg in preview.transfers.unpairedLegs {
            let choice = unpairedChoice(for: leg)
            guard choice != leg.choice else { continue }
            count += choice == .import ? 1 : -1
        }
        return count
    }

    var canEdit: Bool {
        switch phase {
        case .committing, .done: false
        default: true
        }
    }

    var canCommit: Bool {
        phase == .preview && preview != nil && !isDryRunPending
    }

    func duplicateChoice(for entry: ImportPreview.DuplicateEntry) -> DuplicateChoice {
        decisions.duplicates.exceptions[entry.row.sourceId] ?? decisions.duplicates.defaultChoice ?? entry.choice
    }

    func unpairedChoice(for leg: ImportPreview.UnpairedLeg) -> UnpairedChoice {
        decisions.unpairedLegs.exceptions[leg.row.sourceId] ?? decisions.unpairedLegs.defaultChoice ?? leg.choice
    }

    func isDuplicateChanged(_ sourceId: String) -> Bool {
        guard let baseline = baselineDuplicateChoices[sourceId] else { return false }
        let current =
            decisions.duplicates.exceptions[sourceId] ?? decisions.duplicates.defaultChoice
            ?? previewDuplicateChoices[sourceId] ?? baseline
        return current != baseline
    }

    func isUnpairedChanged(_ sourceId: String) -> Bool {
        guard let baseline = baselineUnpairedChoices[sourceId] else { return false }
        let current =
            decisions.unpairedLegs.exceptions[sourceId] ?? decisions.unpairedLegs.defaultChoice
            ?? previewUnpairedChoices[sourceId] ?? baseline
        return current != baseline
    }

    func open(_ url: URL) {
        reset()
        tasks = []
        phase = .reading
        filename = url.lastPathComponent
        let current = generation
        let reader = reader
        track(
            Task { [weak self] in
                let data: Data
                do {
                    data = try await reader.read(url)
                } catch ImportFileError.tooLarge {
                    self?.fail(String(localized: "import.error.fileTooLarge"), generation: current)
                    return
                } catch {
                    self?.fail(String(localized: "import.error.unreadable"), generation: current)
                    return
                }
                self?.received(data, generation: current)
            })
    }

    func setWallet(_ name: String, _ choice: WalletChoice) {
        guard canEdit else { return }
        decisions.wallets[name] = choice
        if choice != .create {
            for (other, value) in decisions.wallets where value == .mergeWallet(name: name) {
                decisions.wallets[other] = .create
            }
        }
        notice = nil
        scheduleDryRun()
    }

    func setCategory(_ name: String, _ choice: CategoryChoice) {
        guard canEdit else { return }
        decisions.categories[name] = choice
        notice = nil
        scheduleDryRun()
    }

    func setDuplicate(_ sourceId: String, _ choice: DuplicateChoice) {
        guard canEdit else { return }
        decisions.duplicates.exceptions[sourceId] = choice
    }

    func setUnpaired(_ sourceId: String, _ choice: UnpairedChoice) {
        guard canEdit else { return }
        decisions.unpairedLegs.exceptions[sourceId] = choice
    }

    func setAllDuplicates(_ choice: DuplicateChoice) {
        guard canEdit else { return }
        decisions.duplicates = Exceptions(defaultChoice: choice)
    }

    func setAllUnpaired(_ choice: UnpairedChoice) {
        guard canEdit else { return }
        decisions.unpairedLegs = Exceptions(defaultChoice: choice)
    }

    func commit() {
        guard canCommit, let file, let token = preview?.previewToken else { return }
        notice = nil
        phase = .committing
        generation += 1
        let current = generation
        let api = api
        let endpoint = ImportEndpoints.commit(
            source: source, file: file, filename: filename, timeZone: timeZone, decisions: decisions,
            previewToken: token)
        track(
            Task { [weak self] in
                do {
                    let result = try await api.send(endpoint)
                    guard let syncNow = self?.finish(result, generation: current) else { return }
                    await syncNow()
                } catch {
                    self?.commitFailed(Self.apiError(error), generation: current)
                }
            })
    }

    func retry() {
        guard case .failed = phase, file != nil else { return }
        debounceTask?.cancel()
        runDryRun()
    }

    func cancel() {
        reset()
        phase = .idle
    }

    func settled() async {
        var index = 0
        while index < tasks.count {
            await tasks[index].value
            index += 1
        }
    }

    private func reset() {
        generation += 1
        debounceTask?.cancel()
        debounceTask = nil
        dryRunTask = nil
        for task in tasks { task.cancel() }
        file = nil
        filename = ""
        preview = nil
        decisions = ImportDecisions()
        notice = nil
        isDryRunPending = false
        commitFailed = false
        baselineDuplicateChoices = [:]
        baselineUnpairedChoices = [:]
        previewDuplicateChoices = [:]
        previewUnpairedChoices = [:]
    }

    private func track(_ task: Task<Void, Never>) {
        tasks.append(task)
    }

    private func isCurrent(_ value: Int) -> Bool {
        value == generation && !Task.isCancelled
    }

    private func received(_ data: Data, generation current: Int) {
        guard isCurrent(current) else { return }
        guard data.count <= Self.maxFileSize else {
            phase = .failed(String(localized: "import.error.fileTooLarge"))
            return
        }
        file = data
        runDryRun()
    }

    private func fail(_ message: String, generation current: Int) {
        guard isCurrent(current) else { return }
        phase = .failed(message)
    }

    private func scheduleDryRun() {
        guard file != nil else { return }
        isDryRunPending = true
        debounceTask?.cancel()
        let debounce = debounce
        let task = Task { [weak self] in
            do {
                try await Task.sleep(for: debounce)
            } catch {
                return
            }
            self?.runDryRun()
        }
        debounceTask = task
        track(task)
    }

    private func runDryRun() {
        guard !Task.isCancelled, let file else { return }
        debounceTask = nil
        isDryRunPending = false
        if commitFailed {
            commitFailed = false
            decisions.duplicates = Exceptions()
            decisions.unpairedLegs = Exceptions()
            notice = String(localized: "import.retryReset")
        }
        generation += 1
        let current = generation
        phase = .previewing
        let api = api
        let endpoint = ImportEndpoints.preview(
            source: source, file: file, filename: filename, timeZone: timeZone, decisions: decisions)
        dryRunTask?.cancel()
        let task = Task { [weak self] in
            do {
                let preview = try await api.send(endpoint)
                self?.show(preview, generation: current)
            } catch {
                self?.fail(Self.apiError(error).userMessage, generation: current)
            }
        }
        dryRunTask = task
        track(task)
    }

    private func show(_ newPreview: ImportPreview, generation current: Int) {
        guard isCurrent(current) else { return }
        preview = newPreview
        previewRevision += 1
        previewDuplicateChoices = Dictionary(
            newPreview.duplicates.map { ($0.row.sourceId, $0.choice) }, uniquingKeysWith: { first, _ in first })
        previewUnpairedChoices = Dictionary(
            newPreview.transfers.unpairedLegs.map { ($0.row.sourceId, $0.choice) }, uniquingKeysWith: { first, _ in first })
        baselineDuplicateChoices.merge(previewDuplicateChoices) { first, _ in first }
        baselineUnpairedChoices.merge(previewUnpairedChoices) { first, _ in first }
        let duplicateIds = Set(newPreview.duplicates.map(\.row.sourceId))
        decisions.duplicates.exceptions = decisions.duplicates.exceptions.filter { duplicateIds.contains($0.key) }
        let legIds = Set(newPreview.transfers.unpairedLegs.map(\.row.sourceId))
        decisions.unpairedLegs.exceptions = decisions.unpairedLegs.exceptions.filter { legIds.contains($0.key) }
        phase = .preview
    }

    private func finish(_ result: ImportResult, generation current: Int) -> (@MainActor () async -> Void)? {
        guard isCurrent(current) else { return nil }
        phase = .done(result)
        return syncNow
    }

    private func commitFailed(_ error: APIError, generation current: Int) {
        guard isCurrent(current) else { return }
        if case .server(status: 409, let message) = error, message == Self.staleMessage {
            runDryRun()
            notice = String(localized: "import.stale")
        } else {
            commitFailed = true
            phase = .failed(error.userMessage)
        }
    }

    private static func apiError(_ error: any Error) -> APIError {
        (error as? APIError) ?? .invalidResponse
    }
}
