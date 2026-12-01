import AppKit

@main struct FirefoxHost {
    @MainActor static func main() async {
        var response: [String: Any] = ["opened": false, "reason": "invalid-request"]
        do {
            let input = FileHandle.standardInput
            func readExactly(_ count: Int) throws -> Data {
                var data = Data()
                while data.count < count {
                    guard let next = try input.read(upToCount: count - data.count), !next.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
                    data.append(next)
                }
                return data
            }
            let prefix = try readExactly(4)
            let length = prefix.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
            guard length > 0, length <= 8192 else { throw CocoaError(.fileReadCorruptFile) }
            let request = try JSONSerialization.jsonObject(with: readExactly(Int(length))) as? [String: String]
            if request?["operation"] == "repositories" {
                response = ["repositories": PRLinkScope.repositories]
            } else if request?["operation"] == "open", let value = request?["url"], let url = URL(string: value),
                      let canonical = PRLink.githubURL(url) {
                if PRLink.isAllowed(canonical, repositories: PRLinkScope.repositories), let link = PRLink.appURL(canonical) {
                    let app = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                    _ = try await NSWorkspace.shared.open([link], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
                    response = ["opened": true]
                } else { response = ["opened": false, "reason": "repository-not-enabled"] }
            }
        } catch { response = ["opened": false, "reason": "app-unavailable"] }
        if let data = try? JSONSerialization.data(withJSONObject: response) {
            var length = UInt32(data.count)
            FileHandle.standardOutput.write(withUnsafeBytes(of: &length) { Data($0) })
            FileHandle.standardOutput.write(data)
        }
    }
}
