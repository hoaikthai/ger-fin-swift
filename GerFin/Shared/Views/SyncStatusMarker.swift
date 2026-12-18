import SwiftUI

struct SyncStatusMarker: View {
    let status: RowSyncStatus?
    let pendingIdentifier: String

    var body: some View {
        switch status {
        case .pending?:
            Label("sync.pending", systemImage: "clock")
                .accessibilityIdentifier(pendingIdentifier)
        case .failed?:
            Label("sync.notSynced", systemImage: "exclamationmark.triangle")
                .foregroundStyle(AppColors.expense)
        case nil:
            EmptyView()
        }
    }
}
