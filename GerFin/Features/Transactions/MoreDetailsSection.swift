import SwiftUI

struct MoreDetailsSection: View {
    @Binding var description: String
    var descriptionFocus: FocusState<Bool>.Binding
    var isExcludedFromReports: Binding<Bool>?
    var events: [EventDTO] = []
    var eventId: Binding<String?>?
    var repeatFrequency: Binding<RecurrenceFrequency?>?
    var endDate: Binding<Date?>?
    var nextDueDate: Date?
    var repeatError: String?
    var descriptionError: String?
    @State private var isExpanded: Bool

    init(
        description: Binding<String>, descriptionFocus: FocusState<Bool>.Binding,
        isExcludedFromReports: Binding<Bool>? = nil,
        events: [EventDTO] = [], eventId: Binding<String?>? = nil,
        repeatFrequency: Binding<RecurrenceFrequency?>? = nil, endDate: Binding<Date?>? = nil,
        nextDueDate: Date? = nil, repeatError: String? = nil, descriptionError: String? = nil, expanded: Bool = false
    ) {
        _description = description
        self.descriptionFocus = descriptionFocus
        self.isExcludedFromReports = isExcludedFromReports
        self.events = events
        self.eventId = eventId
        self.repeatFrequency = repeatFrequency
        self.endDate = endDate
        self.nextDueDate = nextDueDate
        self.repeatError = repeatError
        self.descriptionError = descriptionError
        _isExpanded = State(initialValue: expanded)
    }

    private var summary: String {
        var parts: [String] = []
        if let frequency = repeatFrequency?.wrappedValue { parts.append(Self.title(frequency)) }
        if let name = events.first(where: { $0.id == eventId?.wrappedValue })?.name { parts.append(name) }
        if isExcludedFromReports?.wrappedValue == true { parts.append(String(localized: "transactions.excludedFromReports")) }
        return parts.joined(separator: String(localized: "common.listSeparator"))
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(spacing: 12) {
                TextField("transactions.description", text: $description)
                    .textFieldStyle(.roundedBorder)
                    .focused(descriptionFocus)
                    .accessibilityIdentifier("transaction.description")
                if let descriptionError {
                    Text(descriptionError)
                        .font(.footnote)
                        .foregroundStyle(AppColors.expense)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let eventId {
                    LabeledContent("transactions.event") {
                        Picker("transactions.event", selection: eventId) {
                            Text("transactions.event.none").tag(String?.none)
                            ForEach(events, id: \.id) { event in
                                Text(verbatim: "\(EmojiIcon.event(event)) \(event.name)").tag(Optional(event.id))
                            }
                        }
                        .labelsHidden()
                        .accessibilityIdentifier("transaction.event")
                    }
                }
                if let isExcludedFromReports {
                    VStack(alignment: .leading, spacing: 4) {
                        Toggle("transactions.excludeFromReports", isOn: isExcludedFromReports)
                            .accessibilityIdentifier("transaction.excludeFromReports")
                        Text("transactions.excludeFromReports.footer")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                if let repeatFrequency {
                    repeatRows(repeatFrequency)
                }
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

extension MoreDetailsSection {
    static func title(_ frequency: RecurrenceFrequency) -> String {
        switch frequency {
        case .daily: String(localized: "recurring.frequency.daily")
        case .weekly: String(localized: "recurring.frequency.weekly")
        case .monthly: String(localized: "recurring.frequency.monthly")
        case .yearly: String(localized: "recurring.frequency.yearly")
        }
    }

    @ViewBuilder
    func repeatRows(_ frequency: Binding<RecurrenceFrequency?>) -> some View {
        LabeledContent("transactions.repeat") {
            Picker("transactions.repeat", selection: frequency) {
                Text("transactions.repeat.never").tag(RecurrenceFrequency?.none)
                ForEach(RecurrenceFrequency.allCases, id: \.self) { option in
                    Text(Self.title(option)).tag(Optional(option))
                }
            }
            .labelsHidden()
            .accessibilityIdentifier("transaction.repeat")
        }
        if frequency.wrappedValue != nil, let endDate {
            if let selected = endDate.wrappedValue {
                DatePicker(
                    "transactions.endDate", selection: Binding(get: { selected }, set: { endDate.wrappedValue = $0 }),
                    in: (nextDueDate ?? .distantPast)..., displayedComponents: .date
                )
                .accessibilityIdentifier("transaction.endDate")
                Button("transactions.endDate.remove", role: .destructive) { endDate.wrappedValue = nil }
            } else {
                Button("transactions.endDate.add") { endDate.wrappedValue = nextDueDate ?? .now }
                    .accessibilityIdentifier("transaction.endDate")
            }
        }
        if let repeatError {
            Text(repeatError)
                .font(.footnote)
                .foregroundStyle(.red)
        }
    }
}
