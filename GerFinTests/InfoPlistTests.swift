import Foundation
import Testing

struct InfoPlistTests {
    @Test func debugBuildPointsAtLocalAPI() {
        let value = Bundle.main.object(forInfoDictionaryKey: "APIBaseURL") as? String
        #expect(value == "http://localhost:3000/api/v1")
    }

    @Test func debugBuildAllowsLocalNetworkingOnly() {
        let ats = Bundle.main.object(forInfoDictionaryKey: "NSAppTransportSecurity") as? [String: Any]
        #expect(ats?["NSAllowsLocalNetworking"] as? Bool == true)
        #expect(ats?["NSAllowsArbitraryLoads"] == nil)
    }

    @Test func appTitleIsLocalized() {
        #expect(String(localized: "common.appTitle") == "GerFin")
    }
}
