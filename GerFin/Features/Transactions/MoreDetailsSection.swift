import SwiftUI

struct MoreDetailsSection: View {
    @Binding var description: String
    @Binding var date: Date
    let latestDate: Date
    var accounts: [AccountDTO] = []
    var accountId: Binding<String?>?
    @State private var isExpanded: Bool

    init(description: Binding<String>, date: Binding<Date>, latestDate: Date,
         accounts: [AccountDTO] = [], accountId: Binding<String?>? = nil, expanded: Bool = false) {
        _description = description
        _date = date
        self.latestDate = latestDate
        self.accounts = accounts
        self.accountId = accountId
        _isExpanded = State(initialValue: expanded)
    }

    private var summary: String {
        let dateText = Formatters.date(date)
        guard let name = accounts.first(where: { $0.id == accountId?.wrappedValue })?.name else { return dateText }
        return String(localized: "transactions.moreDetails.summary \(name) \(dateText)")
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(spacing: 12) {
                TextField("transactions.description", text: $description)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("transaction.description")
                if let accountId {
                    LabeledContent("transactions.account") {
                        Picker("transactions.account", selection: accountId) {
                            ForEach(accounts, id: \.id) { account in
                                Text(account.name).tag(Optional(account.id))
                            }
                        }
                        .labelsHidden()
                    }
                }
                DatePicker("transactions.date", selection: $date, in: ...latestDate, displayedComponents: .date)
            }
            .padding(.top, 8)
        } label: {
            HStack {
                Text("transactions.moreDetails")
                Spacer()
                Text(summary)
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
        }
    }
}
