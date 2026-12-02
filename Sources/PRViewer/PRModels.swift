import Foundation

struct DiffLine: Identifiable, Hashable, Sendable {
    let id: Int
    let old: Int?
    let new: Int?
    let text: String
    let kind: Kind
    enum Kind: Sendable { case context, added, removed, header }
}
struct ChangedFile: Identifiable, Hashable, Sendable {
    let id: String
    let lines: [DiffLine]
    var oldSource: String? = nil { didSet { syntaxRevision = UUID() } }
    var newSource: String? = nil { didSet { syntaxRevision = UUID() } }
    var additions: Int? = nil
    var deletions: Int? = nil
    // Copies share a revision; source replacement invalidates syntax without hashing entire files.
    private(set) var syntaxRevision = UUID()
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.lines == rhs.lines && lhs.oldSource == rhs.oldSource && lhs.newSource == rhs.newSource && lhs.additions == rhs.additions && lhs.deletions == rhs.deletions
    }
    func hash(into hasher: inout Hasher) {
        hasher.combine(id); hasher.combine(lines); hasher.combine(oldSource); hasher.combine(newSource); hasher.combine(additions); hasher.combine(deletions)
    }
    var addedLines: Int { additions ?? lines.filter { $0.kind == .added }.count }
    var removedLines: Int { deletions ?? lines.filter { $0.kind == .removed }.count }
}
struct PullRequest: Identifiable, Hashable, Sendable {
    var id: String { "\(repository)#\(number)" }
    let number: Int
    let repository: String
    let title: String
    let author: String
    let requested: Bool
    var files: [ChangedFile]
    var head: String = "demo"
    var base: String = "main"
    var state: String = "open"
    var descriptionText: String? = nil
    var additions: Int? = nil
    var deletions: Int? = nil
    var createdAt: String? = nil
    var closedAt: String? = nil
}
struct ReviewComment: Identifiable, Codable {
    var id = UUID()
    let pr: String
    let account: String
    let commit: String
    let file: String
    let line: Int
    var startLine: Int? = nil
    let side: String
    let body: String
    var posted: Bool
}
let fixtures: [PullRequest] = [
    PullRequest(number: 142, repository: "acme/orbit", title: "Cache repository responses", author: "maya", requested: true, files: [
        ChangedFile(id: "Sources/RepositoryStore.swift", lines: [
            .init(id: 1, old: 18, new: 18, text: "func repositories() async throws -> [Repository] {", kind: .context),
            .init(id: 2, old: 19, new: nil, text: "    return try await client.fetchRepositories()", kind: .removed),
            .init(id: 3, old: nil, new: 19, text: "    if let cached = cache.repositories {", kind: .added),
            .init(id: 4, old: nil, new: 20, text: "        return cached", kind: .added),
            .init(id: 5, old: nil, new: 21, text: "    }", kind: .added),
            .init(id: 6, old: nil, new: 22, text: "    let result = try await client.fetchRepositories()", kind: .added),
            .init(id: 7, old: nil, new: 23, text: "    cache.repositories = result", kind: .added),
            .init(id: 8, old: nil, new: 24, text: "    return result", kind: .added),
            .init(id: 9, old: 20, new: 25, text: "}", kind: .context)
        ]),
        ChangedFile(id: "Tests/RepositoryStoreTests.swift", lines: [
            .init(id: 1, old: nil, new: 1, text: "@Test func reusesCachedRepositories() async throws {", kind: .added),
            .init(id: 2, old: nil, new: 2, text: "    let store = RepositoryStore(client: stub)", kind: .added),
            .init(id: 3, old: nil, new: 3, text: "    _ = try await store.repositories()", kind: .added),
            .init(id: 4, old: nil, new: 4, text: "    _ = try await store.repositories()", kind: .added),
            .init(id: 5, old: nil, new: 5, text: "    #expect(stub.requestCount == 1)", kind: .added),
            .init(id: 6, old: nil, new: 6, text: "}", kind: .added)
        ])]),
    PullRequest(number: 87, repository: "acme/compass", title: "Clarify empty state copy", author: "leo", requested: false, files: [
        ChangedFile(id: "Sources/EmptyState.swift", lines: [
            .init(id: 1, old: 12, new: nil, text: "Text(\"Nothing here\")", kind: .removed),
            .init(id: 2, old: nil, new: 12, text: "Text(\"You're all caught up\")", kind: .added)
        ])])
]

