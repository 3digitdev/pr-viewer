import SwiftUI

struct LineChanges: View {
    let additions: Int?
    let deletions: Int?
    var body: some View {
        HStack(spacing: 5) {
            if let additions { Text("+" + String(additions)).foregroundStyle(AppTheme.success) }
            if let deletions { Text("−" + String(deletions)).foregroundStyle(AppTheme.removed) }
        }.monospacedDigit().fixedSize()
    }
}
struct PRMetrics: View {
    let pr: PullRequest
    var stack: StackPosition? = nil
    var textFont: Font = AppTheme.metadataFont
    var body: some View {
        HStack(spacing: 8) {
            LineChanges(additions: pr.additions, deletions: pr.deletions)
            if let age = PRAge.label(createdAt: pr.createdAt, closedAt: pr.closedAt) {
                Text(age).foregroundStyle(AppTheme.secondary)
            }
            if let stack {
                HStack(spacing: 4) {
                    Image(systemName: "square.3.layers.3d")
                    Text(stack.label)
                }
                    .foregroundStyle(AppTheme.secondary)
                    .help("Stack position \(stack.position) of \(stack.count), counting from the base")
                    .accessibilityLabel("Stack position \(stack.position) of \(stack.count)")
            }
        }.font(textFont).monospacedDigit().fixedSize()
    }
}
@MainActor enum PRAge {
    private static let standard = ISO8601DateFormatter()
    private static let fractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter(); formatter.formatOptions.insert(.withFractionalSeconds); return formatter
    }()
    static func label(createdAt: String?, closedAt: String? = nil, now: Date = Date()) -> String? {
        guard let createdAt, let start = date(createdAt) else { return nil }
        let end = closedAt.flatMap(date) ?? now
        let elapsed = max(0, end.timeIntervalSince(start))
        return elapsed < 86_400 ? "\(Int(elapsed / 3600))h" : "\(Int(elapsed / 86_400))d"
    }
    private static func date(_ source: String) -> Date? {
        standard.date(from: source) ?? fractional.date(from: source)
    }
}
extension CachedPR {
    func pull(repository: String, requested: Bool = false) -> PullRequest {
        PullRequest(number: number, repository: repository, title: title, author: author, requested: requested, files: [], additions: additions, deletions: deletions, createdAt: createdAt, closedAt: closedAt)
    }
}
private struct PRMetadata: Decodable, Sendable {
    let number: Int; let title: String; let author: APIUser?
    let additions: Int; let deletions: Int; let createdAt: String; let closedAt: String?
    var cached: CachedPR { CachedPR(number: number, title: title, author: author?.login ?? "ghost", additions: additions, deletions: deletions, createdAt: createdAt, closedAt: closedAt) }
}
extension GitHubClient {
    @MainActor func openPRMetadata(repository: String) async throws -> [CachedPR] {
        struct Page: Decodable, Sendable {
            struct Repository: Decodable, Sendable {
                struct Connection: Decodable, Sendable { let nodes: [PRMetadata]; let pageInfo: GraphPage }
                let pullRequests: Connection
            }
            let repository: Repository?
        }
        let parts = repository.split(separator: "/")
        guard parts.count == 2 else { throw GitHubFailure(message: "Invalid repository.") }
        var after: String?, records: [CachedPR] = []
        repeat {
            let page: Page = try await graph("query($owner:String!,$name:String!,$after:String) { repository(owner:$owner,name:$name) { pullRequests(first:100,states:OPEN,orderBy:{field:UPDATED_AT,direction:DESC},after:$after) { nodes { number title author { login } additions deletions createdAt closedAt } pageInfo { hasNextPage endCursor } } } }", variables: ["owner": String(parts[0]), "name": String(parts[1]), "after": after as Any? ?? NSNull()])
            guard let result = page.repository?.pullRequests else { throw GitHubFailure(message: "PR metadata unavailable.") }
            records += result.nodes.map(\.cached)
            if !result.pageInfo.hasNextPage { return records }
            guard let cursor = result.pageInfo.endCursor, cursor != after, records.count < 10_000 else { throw GitHubFailure(message: "PR metadata pagination limit exceeded.") }
            after = cursor
        } while true
    }
    @MainActor func prMetadata(repository: String, numbers: [Int]) async throws -> [CachedPR] {
        struct Result: Decodable, Sendable { let repository: [String: PRMetadata?]? }
        let parts = repository.split(separator: "/")
        guard parts.count == 2 else { throw GitHubFailure(message: "Invalid repository.") }
        var records: [CachedPR] = []
        for start in stride(from: 0, to: numbers.count, by: 50) {
            let batch = numbers.dropFirst(start).prefix(50)
            let aliases = batch.map { "pr\($0): pullRequest(number:\($0)) { number title author { login } additions deletions createdAt closedAt }" }.joined(separator: "\n")
            let result: Result = try await graph("query($owner:String!,$name:String!) { repository(owner:$owner,name:$name) { \(aliases) } }", variables: ["owner": String(parts[0]), "name": String(parts[1])])
            records += batch.compactMap { (result.repository?["pr\($0)"] ?? nil)?.cached }
        }
        return records
    }
}
