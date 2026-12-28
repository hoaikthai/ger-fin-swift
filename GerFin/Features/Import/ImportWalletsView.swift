import SwiftUI

struct ImportWalletsView: View {
    let model: ImportFlowModel
    let reader: LocalReader

    @State private var accounts: [AccountDTO] = []

    var body: some View {
        let wallets = model.preview?.wallets ?? []
        List {
            ForEach(wallets) { wallet in
                Section {
                    picker(wallet, wallets: wallets)
                    ForEach(Array(wallet.warnings.enumerated()), id: \.offset) { _, code in
                        Label(ImportText.warning(code, currency: wallet.currency), systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
            }
        }
        .navigationTitle("import.section.wallets")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { load() }
    }

    private func picker(_ wallet: ImportPreview.WalletEntry, wallets: [ImportPreview.WalletEntry]) -> some View {
        let targets = accounts.filter { $0.currency == wallet.currency }
        let newWallets = wallets.filter {
            $0.name != wallet.name && $0.currency == wallet.currency && choice(for: $0) == .create
        }
        return Picker(
            selection: Binding(
                get: { choice(for: wallet) },
                set: { model.setWallet(wallet.name, $0) }
            )
        ) {
            Text("import.wallet.create").tag(WalletChoice.create)
            if !targets.isEmpty {
                Section("import.wallet.merge") {
                    ForEach(targets, id: \.id) { account in
                        accountLabel(account).tag(WalletChoice.merge(accountId: account.id))
                    }
                }
            }
            if !newWallets.isEmpty {
                Section("import.wallet.mergeWallet") {
                    ForEach(newWallets) { other in
                        Text(other.name).tag(WalletChoice.mergeWallet(name: other.name))
                    }
                }
            }
            Text("import.wallet.skip").tag(WalletChoice.skip)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(wallet.name)
                Text(Formatters.currency(wallet.net, code: wallet.currency))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .pickerStyle(.navigationLink)
        .disabled(!model.canEdit)
        .accessibilityIdentifier("import.wallet.row")
    }

    private func accountLabel(_ account: AccountDTO) -> Text {
        account.isActive ? Text(account.name) : Text("import.wallet.inactive \(account.name)")
    }

    private func choice(for wallet: ImportPreview.WalletEntry) -> WalletChoice {
        model.decisions.wallets[wallet.name] ?? wallet.choice
    }

    private func load() {
        do {
            accounts = try reader.all(AccountDTO.self)
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        } catch {
            accounts = []
        }
    }
}
