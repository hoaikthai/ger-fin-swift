import SwiftUI

/// The one sync message the dashboard shows (design §7.3).
enum SyncBannerKind: Equatable {
    case none
    case syncing
    case offline(lastSyncedAt: Date?)
    case signIn
    case failed(Int)
    case error(String)

    static func resolve(
        phase: SyncStatus.Phase, failedCount: Int, lastSyncedAt: Date?, lastError: String? = nil
    ) -> SyncBannerKind {
        switch phase {
        case .needsSignIn: return .signIn
        case .offline: return .offline(lastSyncedAt: lastSyncedAt)
        default: break
        }
        if failedCount > 0 { return .failed(failedCount) }
        switch phase {
        case .error(let message): return .error(message)
        case .syncing: return lastError.map { .error($0) } ?? .syncing
        default: return .none
        }
    }
}

struct SyncBanner: View {
    let status: SyncStatus
    let signIn: () -> Void
    let showFailed: () -> Void
    /// "Syncing…" only appears when a run takes longer than a second.
    @State private var syncingIsSlow = false

    var body: some View {
        content
            .font(.footnote)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("sync.banner")
            .task(id: status.phase) {
                syncingIsSlow = false
                guard status.phase == .syncing else { return }
                do {
                    try await Task.sleep(for: .seconds(1))
                    syncingIsSlow = true
                } catch {
                    return
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch SyncBannerKind.resolve(
            phase: status.phase, failedCount: status.failedCount, lastSyncedAt: status.lastSyncedAt,
            lastError: status.lastError)
        {
        case .none:
            EmptyView()
        case .syncing:
            if syncingIsSlow {
                Label("sync.syncing", systemImage: "arrow.triangle.2.circlepath")
                    .foregroundStyle(.secondary)
            }
        case .offline(let lastSyncedAt):
            Group {
                if let lastSyncedAt {
                    Label(
                        "sync.offlineUpdated \(lastSyncedAt.formatted(.relative(presentation: .named)))",
                        systemImage: "wifi.slash")
                } else {
                    Label("sync.offline", systemImage: "wifi.slash")
                }
            }
            .foregroundStyle(.secondary)
        case .signIn:
            Button(action: signIn) {
                Label("sync.signIn", systemImage: "person.crop.circle.badge.exclamationmark")
            }
            .foregroundStyle(AppColors.budget)
        case .failed(let count):
            Button(action: showFailed) {
                Label("sync.failed \(count)", systemImage: "exclamationmark.triangle")
            }
            .foregroundStyle(AppColors.expense)
        case .error(let message):
            Label("sync.error \(message)", systemImage: "exclamationmark.icloud")
                .foregroundStyle(.secondary)
        }
    }
}
