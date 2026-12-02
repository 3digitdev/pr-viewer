import Foundation
import Security

struct GitHubFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
enum TokenVault {
    static let service = Bundle.main.bundleIdentifier == "local.prviewer.preview" ? "local.prviewer.preview.github" : "local.reviewdesk.github"
    static var query: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "github.com"] }
    static func read() throws -> String? {
        var q = query; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var value: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &value)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = value as? Data, let token = String(data: data, encoding: .utf8) else { throw GitHubFailure(message: "Unable to read GitHub token from Keychain (\(status)).") }
        return token
    }
    static func write(_ token: String) throws {
        let data = Data(token.utf8)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var q = query; q[kSecValueData as String] = data; q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let added = SecItemAdd(q as CFDictionary, nil)
            guard added == errSecSuccess else { throw GitHubFailure(message: "Unable to save token in Keychain (\(added)).") }
        } else if status != errSecSuccess { throw GitHubFailure(message: "Unable to update Keychain (\(status)).") }
    }
    static func delete() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw GitHubFailure(message: "Unable to remove token (\(status)).") }
    }
}
struct APIUser: Decodable, Sendable { let login: String }
struct APIRepo: Decodable, Sendable { let full_name: String }
struct APIBranch: Decodable, Sendable { let sha: String; let ref: String }
struct APIPull: Decodable, Sendable {
    let number: Int; let title: String; let body: String?; let user: APIUser; let head: APIBranch; let base: APIBranch; let state: String
    let additions: Int?; let deletions: Int?; let created_at: String?; let closed_at: String?
}
struct APIFile: Decodable, Sendable { let filename: String; let previous_filename: String?; let patch: String?; let additions: Int; let deletions: Int }
struct SearchResult: Decodable, Sendable {
    struct Item: Decodable, Sendable { let number: Int; let title: String; let user: APIUser; let repository_url: String; let updated_at: String? }
    let items: [Item]
    let total_count: Int
    let incomplete_results: Bool
}
private struct APIRejection: Decodable { let message: String }
struct APIAck: Decodable, Sendable { let id: Int }
struct GitHubClient: Sendable {
    let token: String
    private static let uncachedSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()
    var session: URLSession = Self.uncachedSession
    var cliDirectory: String? = nil
    func request<T: Decodable & Sendable>(_ path: String, method: String = "GET", body: Data? = nil) async throws -> T {
        guard let url = URL(string: "https://api.github.com" + path), url.host == "api.github.com" else { throw GitHubFailure(message: "Invalid GitHub API path.") }
        if let directory = cliDirectory {
            var args = ["api", "--hostname", "github.com", "--method", method, "-H", "Accept: application/vnd.github+json", "-H", "X-GitHub-Api-Version: 2026-03-10", path]
            if body != nil { args += ["--input", "-"] }
            let data = try await Commands.run(try Commands.ghPath(), args, directory: directory, input: body)
            return try JSONDecoder().decode(T.self, from: data.isEmpty ? Data("{}".utf8) : data)
        }
        var request = URLRequest(url: url)
        request.httpMethod = method; request.httpBody = body; request.timeoutInterval = 30
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2026-03-10", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("PR Viewer", forHTTPHeaderField: "User-Agent")
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw GitHubFailure(message: "GitHub returned an invalid response.") }
        guard (200..<300).contains(http.statusCode) else {
            let explanation: String
            switch http.statusCode {
            case 401: explanation = "Token expired or invalid. Replace it in Account."
            case 403: explanation = "Access denied or rate limited. Check token permissions and organization approval/SSO."
            case 404: explanation = "Not found, or this token cannot access the repository."
            case 409: explanation = "GitHub found a conflict. Refresh the PR; conflicting branches must be resolved before merging."
            case 422: explanation = "GitHub rejected the change. Check the PR state, branch, and repository requirements."
            default: explanation = "GitHub request failed."
            }
            let detail = (try? JSONDecoder().decode(APIRejection.self, from: data))?.message
            let safeDetail = detail.map { token.isEmpty ? String($0.prefix(500)) : String($0.prefix(500)).replacingOccurrences(of: token, with: "[redacted]") }
            throw GitHubFailure(message: "\(explanation) (HTTP \(http.statusCode))" + (safeDetail.map { " " + $0 } ?? ""))
        }
        return try JSONDecoder().decode(T.self, from: data.isEmpty ? Data("{}".utf8) : data)
    }
    func all<T: Decodable & Sendable>(_ path: String) async throws -> [T] {
        var result: [T] = []
        for page in 1...100 {
            let batch: [T] = try await request(path + (path.contains("?") ? "&" : "?") + "per_page=100&page=\(page)")
            result += batch
            if batch.count < 100 { return result }
        }
        throw GitHubFailure(message: "This result exceeds the supported pagination limit. Narrow the repository selection.")
    }
    func search(_ query: String, page: Int = 1) async throws -> SearchResult {
        guard (1...20).contains(page) else { throw GitHubFailure(message: "Narrow the search to browse beyond GitHub's first 1,000 matches.") }
        var components = URLComponents()
        components.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "sort", value: "updated"), URLQueryItem(name: "order", value: "desc"), URLQueryItem(name: "per_page", value: "50"), URLQueryItem(name: "page", value: String(page))]
        let result: SearchResult = try await request("/search/issues?" + (components.percentEncodedQuery ?? ""))
        guard !result.incomplete_results else { throw GitHubFailure(message: "GitHub search timed out. Refresh to try again.") }
        return result
    }
    @MainActor func post(_ path: String, payload: [String: Any]) async throws {
        let data = try JSONSerialization.data(withJSONObject: payload)
        let _: APIAck = try await request(path, method: "POST", body: data)
    }
}

// Only actual patch lines are commentable; hunk headers and absent patches are never given line targets.
enum PatchParser {
    static func parse(_ patch: String) -> [DiffLine] {
        var old = 0, new = 0
        var active = false
        var result: [DiffLine] = []
        for raw in patch.components(separatedBy: "\n") {
            if raw.hasPrefix("@@") {
                let pieces = raw.split(separator: " ")
                if pieces.count >= 3,
                   let a = Int(pieces[1].dropFirst().split(separator: ",")[0]),
                   let b = Int(pieces[2].dropFirst().split(separator: ",")[0]) { old = a; new = b; active = true }
                result.append(.init(id: result.count, old: nil, new: nil, text: raw, kind: .header))
            } else if active, let prefix = raw.first {
                switch prefix {
                case "+": result.append(.init(id: result.count, old: nil, new: new, text: String(raw.dropFirst()), kind: .added)); new += 1
                case "-": result.append(.init(id: result.count, old: old, new: nil, text: String(raw.dropFirst()), kind: .removed)); old += 1
                case " ": result.append(.init(id: result.count, old: old, new: new, text: String(raw.dropFirst()), kind: .context)); old += 1; new += 1
                default: break
                }
            }
        }
        return result
    }
}

struct APIComparison: Decodable, Sendable {
    struct Commit: Decodable, Sendable { let sha: String }
    let merge_base_commit: Commit
}
struct APIFileContent: Decodable, Sendable { let content: String?; let encoding: String? }
extension GitHubClient {
    func source(repository: String, commit: String?, path: String, local: LocalRepository?) async -> String? {
        guard let commit, !Task.isCancelled else { return nil }
        if let local, let data = try? await Commands.run("/usr/bin/git", ["show", "\(commit):\(path)"], directory: local.path), data.count <= 2_000_000,
           let source = String(data: data, encoding: .utf8), !source.contains("\0") {
            return source
        }
        guard !Task.isCancelled else { return nil }
        var allowed = CharacterSet.urlPathAllowed; allowed.remove(charactersIn: "?#%")
        guard let encoded = path.addingPercentEncoding(withAllowedCharacters: allowed),
              let result: APIFileContent = try? await request("/repos/\(repository)/contents/\(encoded)?ref=\(commit)"), result.encoding == "base64",
              let content = result.content, let data = Data(base64Encoded: content, options: .ignoreUnknownCharacters), data.count <= 2_000_000,
              let source = String(data: data, encoding: .utf8), !source.contains("\0") else { return nil }
        return source
    }
}


struct GitHubPage<Element: Sendable>: Sendable {
    let items: [Element]
    let total: Int
}
extension GitHubClient {
    func pages<Element: Sendable>(_ fetch: @Sendable (Int) async throws -> GitHubPage<Element>) async throws -> [Element] {
        var result: [Element] = []
        for page in 1...100 {
            try Task.checkCancellation()
            let next = try await fetch(page)
            result += next.items
            if result.count >= next.total { return result }
            guard !next.items.isEmpty else { throw GitHubFailure(message: "GitHub returned an incomplete page. Refresh to retry.") }
        }
        throw GitHubFailure(message: "GitHub’s pagination limit was reached. Open GitHub to see the complete result.")
    }
}
