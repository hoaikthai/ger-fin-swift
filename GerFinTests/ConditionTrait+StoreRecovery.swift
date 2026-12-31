import Foundation
import Testing

extension Trait where Self == ConditionTrait {
    static var storeRecoverySupported: Self {
        .enabled(
            if: ProcessInfo.processInfo.isOperatingSystemAtLeast(
                OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 0)),
            "iOS 26 reports a bad store only as loadIssueModelContainer")
    }
}
