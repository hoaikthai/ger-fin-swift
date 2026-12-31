enum AppVersion {
    static func current(from info: [String: Any]) -> String? {
        guard let version = info["CFBundleShortVersionString"] as? String, !version.isEmpty else { return nil }
        guard let build = info["CFBundleVersion"] as? String, !build.isEmpty else { return version }
        return "\(version) (\(build))"
    }
}
