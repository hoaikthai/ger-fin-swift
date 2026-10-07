import Foundation

enum LoadState<Value: Sendable>: Sendable {
    case idle
    case loading
    case loaded(Value)
    case failed(String)

    var value: Value? {
        if case .loaded(let value) = self { value } else { nil }
    }

    /// True before the first value arrives (show a redacted skeleton).
    var isPlaceholder: Bool {
        switch self {
        case .idle, .loading: true
        case .loaded, .failed: false
        }
    }

    var errorMessage: String? {
        if case .failed(let message) = self { message } else { nil }
    }
}

extension LoadState: Equatable where Value: Equatable {}

struct BudgetLeft: Equatable, Sendable {
    let amount: Double
    let currency: String
}
