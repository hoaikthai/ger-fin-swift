import SwiftUI

/// Error line + retry for a single dashboard card. Colours inherit from the caller.
struct InlineErrorView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(message, systemImage: "exclamationmark.triangle")
                .font(.footnote)
            Button("common.retry", action: retry)
                .font(.footnote.bold())
        }
    }
}
