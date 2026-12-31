import Testing

@testable import GerFin

struct AppVersionTests {
    @Test func combinesVersionAndBuild() {
        let info: [String: Any] = ["CFBundleShortVersionString": "1.2", "CFBundleVersion": "34"]
        #expect(AppVersion.current(from: info) == "1.2 (34)")
    }

    @Test func omitsMissingBuild() {
        #expect(AppVersion.current(from: ["CFBundleShortVersionString": "1.2"]) == "1.2")
    }

    @Test func isNilWithoutVersion() {
        #expect(AppVersion.current(from: [:]) == nil)
    }
}
