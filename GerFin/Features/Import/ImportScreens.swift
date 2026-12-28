import SwiftUI

@MainActor
struct ImportScreens {
    let api: any APIClient
    let reader: LocalReader
    let network: any NetworkMonitoring
    let engine: SyncEngine
    let fileReader: any ImportFileReading
    let picksFile: Bool

    init(
        api: any APIClient, reader: LocalReader, network: any NetworkMonitoring, engine: SyncEngine,
        fileReader: any ImportFileReading, picksFile: Bool
    ) {
        self.api = api
        self.reader = reader
        self.network = network
        self.engine = engine
        self.fileReader = fileReader
        self.picksFile = picksFile
    }

    init(environment: AppEnvironment) {
        self.init(
            api: environment.api, reader: environment.reader, network: environment.network,
            engine: environment.engine, fileReader: environment.importFileReader,
            picksFile: environment.importPicksFile)
    }

    func flow() -> ImportSourceListView {
        let engine = engine
        return ImportSourceListView(
            model: ImportFlowModel(api: api, reader: fileReader, syncNow: { await engine.syncNow() }),
            reader: reader, network: network, picksFile: picksFile)
    }
}
