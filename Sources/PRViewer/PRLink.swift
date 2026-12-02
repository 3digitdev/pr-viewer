import Foundation

// Shared with the small browser-routing helper. Never interprets URLs as commands.
enum PRLink {
    static func githubURL(_ url: URL) -> URL? {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              ["https", "http", "prviewer"].contains(parts.scheme?.lowercased() ?? ""),
              parts.host?.lowercased() == "github.com", parts.user == nil, parts.password == nil, parts.port == nil else { return nil }
        let path = url.pathComponents.filter { $0 != "/" }
        guard path.count >= 4, path[2] == "pull", let number = Int(path[3]), number > 0,
              path[0].range(of: "^[A-Za-z0-9][A-Za-z0-9-]*$", options: .regularExpression) != nil,
              path[1].range(of: "^[A-Za-z0-9_.-]+$", options: .regularExpression) != nil,
              path[1] != ".", path[1] != ".." else { return nil }
        return URL(string: "https://github.com/\(path[0])/\(path[1])/pull/\(number)")
    }
    static func appURL(_ url: URL) -> URL? {
        guard let canonical = githubURL(url), var parts = URLComponents(url: canonical, resolvingAgainstBaseURL: false) else { return nil }
        parts.scheme = "prviewer"; return parts.url
    }
}

// Shared repository scope for the app, router and Firefox native host.
enum PRLinkScope {
    static var preferences: UserDefaults { UserDefaults(suiteName: Bundle.main.bundleIdentifier == "local.prviewer.preview" ? "local.prviewer.preview.linkrouter" : "local.reviewdesk.linkrouter")! }
    static var repositories: [String] { preferences.stringArray(forKey: "repositories") ?? [] }
    static func remember(_ repository: String) {
        guard let url = URL(string: "https://github.com/" + repository + "/pull/1"),
              PRLink.repository(url)?.caseInsensitiveCompare(repository) == .orderedSame else { return }
        var values = repositories
        if !values.contains(where: { $0.caseInsensitiveCompare(repository) == .orderedSame }) {
            values.append(repository); preferences.set(values.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }, forKey: "repositories")
        }
    }
}
extension PRLink {
    static func repository(_ url: URL) -> String? {
        guard let url = githubURL(url) else { return nil }
        return url.pathComponents[1...2].joined(separator: "/")
    }
    static func isAllowed(_ url: URL, repositories: [String]) -> Bool {
        guard let repository = repository(url) else { return false }
        return repositories.contains { $0.caseInsensitiveCompare(repository) == .orderedSame }
    }
    static func browserURL(_ url: URL) -> URL {
        guard githubURL(url) != nil, var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        var query = (parts.queryItems ?? []).filter { !["prviewer_open", "prviewer_browser"].contains($0.name) }
        query.append(URLQueryItem(name: "prviewer_browser", value: "1")); parts.queryItems = query
        return parts.url ?? url
    }
}
