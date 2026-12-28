import Foundation

enum WalletChoice: Codable, Hashable, Sendable {
    case create
    case merge(accountId: String)
    case mergeWallet(name: String)
    case skip

    private static let walletPrefix = "wallet:"

    private enum CodingKeys: String, CodingKey {
        case create, merge, skip
    }

    private struct Empty: Codable {}

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let target = try container.decodeIfPresent(String.self, forKey: .merge) {
            if target.hasPrefix(Self.walletPrefix) {
                self = .mergeWallet(name: String(target.dropFirst(Self.walletPrefix.count)))
            } else {
                self = .merge(accountId: target)
            }
        } else if container.contains(.create) {
            self = .create
        } else if container.contains(.skip) {
            self = .skip
        } else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Unknown wallet choice"))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .create: try container.encode(Empty(), forKey: .create)
        case .merge(let accountId): try container.encode(accountId, forKey: .merge)
        case .mergeWallet(let name): try container.encode(Self.walletPrefix + name, forKey: .merge)
        case .skip: try container.encode(Empty(), forKey: .skip)
        }
    }
}

enum CategoryChoice: Codable, Hashable, Sendable {
    case existing(String)
    case create(parentId: String?)

    private enum CodingKeys: String, CodingKey {
        case existing, create
    }

    private enum CreateKeys: String, CodingKey {
        case parentId
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let categoryId = try container.decodeIfPresent(String.self, forKey: .existing) {
            self = .existing(categoryId)
        } else if container.contains(.create) {
            let create = try container.nestedContainer(keyedBy: CreateKeys.self, forKey: .create)
            self = .create(parentId: try create.decodeIfPresent(String.self, forKey: .parentId))
        } else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Unknown category choice"))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .existing(let categoryId):
            try container.encode(categoryId, forKey: .existing)
        case .create(let parentId):
            var create = container.nestedContainer(keyedBy: CreateKeys.self, forKey: .create)
            if let parentId {
                try create.encode(parentId, forKey: .parentId)
            } else {
                try create.encodeNil(forKey: .parentId)
            }
        }
    }
}

enum DuplicateChoice: String, Codable, Hashable, Sendable {
    case keepExisting, addSeparate
}

enum UnpairedChoice: String, Codable, Hashable, Sendable {
    case `import` = "import"
    case skip
}
