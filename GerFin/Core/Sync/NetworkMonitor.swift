import Foundation
import Network

@MainActor
protocol NetworkMonitoring: AnyObject {
    var isOnline: Bool { get }
    /// Called on the main actor when connectivity changes.
    var onChange: (Bool) -> Void { get set }
}

/// Live connectivity from `NWPathMonitor`.
@MainActor
final class NetworkMonitor: NetworkMonitoring {
    private(set) var isOnline = true
    var onChange: (Bool) -> Void = { _ in }
    private let monitor = NWPathMonitor()

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in self?.update(online) }
        }
        monitor.start(queue: DispatchQueue(label: "com.gerfin.app.network"))
    }

    deinit {
        monitor.cancel()
    }

    private func update(_ online: Bool) {
        guard online != isOnline else { return }
        isOnline = online
        onChange(online)
    }
}

/// Fixed connectivity for tests and the UI-test stub launch.
@MainActor
final class FixedNetworkMonitor: NetworkMonitoring {
    var isOnline: Bool {
        didSet { if isOnline != oldValue { onChange(isOnline) } }
    }
    var onChange: (Bool) -> Void = { _ in }

    init(isOnline: Bool) {
        self.isOnline = isOnline
    }
}
