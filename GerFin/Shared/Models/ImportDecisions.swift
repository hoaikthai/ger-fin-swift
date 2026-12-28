import Foundation

struct Exceptions<C: Codable & Hashable & Sendable>: Codable, Hashable, Sendable {
    var defaultChoice: C? = nil
    var exceptions: [String: C] = [:]

    private enum CodingKeys: String, CodingKey {
        case defaultChoice = "default"
        case exceptions
    }

    init(defaultChoice: C? = nil, exceptions: [String: C] = [:]) {
        self.defaultChoice = defaultChoice
        self.exceptions = exceptions
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        defaultChoice = try container.decodeIfPresent(C.self, forKey: .defaultChoice)
        exceptions = try container.decodeIfPresent([String: C].self, forKey: .exceptions) ?? [:]
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(defaultChoice, forKey: .defaultChoice)
        try container.encode(exceptions, forKey: .exceptions)
    }
}

struct ImportDecisions: Codable, Equatable, Sendable {
    var wallets: [String: WalletChoice] = [:]
    var categories: [String: CategoryChoice] = [:]
    var duplicates = Exceptions<DuplicateChoice>()
    var unpairedLegs = Exceptions<UnpairedChoice>()

    static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }

    private enum CodingKeys: String, CodingKey {
        case wallets, categories, duplicates, unpairedLegs
    }

    init(
        wallets: [String: WalletChoice] = [:], categories: [String: CategoryChoice] = [:],
        duplicates: Exceptions<DuplicateChoice> = Exceptions(), unpairedLegs: Exceptions<UnpairedChoice> = Exceptions()
    ) {
        self.wallets = wallets
        self.categories = categories
        self.duplicates = duplicates
        self.unpairedLegs = unpairedLegs
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        wallets = try container.decodeIfPresent([String: WalletChoice].self, forKey: .wallets) ?? [:]
        categories = try container.decodeIfPresent([String: CategoryChoice].self, forKey: .categories) ?? [:]
        duplicates = try container.decodeIfPresent(Exceptions<DuplicateChoice>.self, forKey: .duplicates) ?? Exceptions()
        unpairedLegs = try container.decodeIfPresent(Exceptions<UnpairedChoice>.self, forKey: .unpairedLegs) ?? Exceptions()
    }

    func jsonString() -> String {
        let data = (try? Self.encoder.encode(self)) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }
}
