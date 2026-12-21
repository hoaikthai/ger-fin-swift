import Foundation
import Observation

@MainActor
@Observable
final class SettingsModel {
    private(set) var isAvailable = false
    private(set) var baseCurrency = DashboardViewModel.fallbackCurrency
    private(set) var currencies: [String] = []
    private(set) var defaultAccountId: String?
    private(set) var accounts: [AccountDTO] = []
    private(set) var firstWeekday = 0
    private(set) var errorMessage: String?

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let repository: SettingsRepository
    @ObservationIgnored private let phoneCalendar: Calendar

    init(reader: LocalReader, repository: SettingsRepository, phoneCalendar: Calendar = .autoupdatingCurrent) {
        self.reader = reader
        self.repository = repository
        self.phoneCalendar = phoneCalendar
    }

    var revision: Int { reader.revision }

    var weekdayChoices: [Int] {
        (0..<7).map { (phoneCalendar.firstWeekday - 1 + $0) % 7 + 1 }
    }

    var phoneChoiceLabel: String {
        String(format: String(localized: "settings.firstWeekday.phone"), dayName(phoneCalendar.firstWeekday))
    }

    func dayName(_ day: Int) -> String {
        phoneCalendar.weekdaySymbols[day - 1]
    }

    func load() {
        do {
            let settings = try reader.settings()
            let activeAccounts = try reader.all(AccountDTO.self)
                .filter(\.isActive)
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            isAvailable = settings != nil
            baseCurrency = settings?.baseCurrency ?? DashboardViewModel.fallbackCurrency
            currencies = CurrencyChoices.codes(rates: try reader.rates(), baseCurrency: baseCurrency)
            accounts = activeAccounts
            defaultAccountId = settings?.defaultAccountId.flatMap { id in
                activeAccounts.contains { $0.id == id } ? id : nil
            }
            firstWeekday = settings?.firstWeekday ?? 0
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    func setBaseCurrency(_ code: String) {
        write { try repository.setBaseCurrency(code) }
    }

    func setDefaultAccount(_ id: String?) {
        write { try repository.setDefaultAccount(id) }
    }

    func setFirstWeekday(_ day: Int) {
        write { try repository.setFirstWeekday(day) }
    }

    func dismissError() {
        errorMessage = nil
    }

    private func write(_ change: () throws -> Void) {
        guard isAvailable else { return }
        do {
            try change()
            load()
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }
}
