import SwiftUI

extension GitHubClient {
    @MainActor func authoredPullRequests(repository: String, login: String) async throws -> [StackPR] {
        struct Page: Decodable, Sendable {
            struct Search: Decodable, Sendable {
                struct Info: Decodable, Sendable { let hasNextPage: Bool; let endCursor: String? }
                let nodes: [StackPR]; let pageInfo: Info
            }
            let search: Search
        }
        let query = """
        query($query:String!,$after:String) {
          search(query:$query,type:ISSUE,first:100,after:$after) {
            nodes { ... on PullRequest {
              number title state isDraft reviewDecision headRefOid additions deletions changedFiles createdAt headRefName baseRefName
              comments { totalCount }
              reviewThreads(first:100) { totalCount nodes { isResolved } }
              commits(last:1) { nodes { commit { statusCheckRollup { state } } } }
            } }
            pageInfo { hasNextPage endCursor }
          }
        }
        """
        var result: [StackPR] = [], cursor: String?
        for _ in 0..<10 {
            var variables: [String: Any] = ["query": "repo:\(repository) is:pr is:open author:\(login) sort:updated-desc"]
            if let cursor { variables["after"] = cursor }
            let page: Page = try await graph(query, variables: variables)
            result += page.search.nodes
            if !page.search.pageInfo.hasNextPage { return result }
            guard let next = page.search.pageInfo.endCursor, next != cursor else {
                throw GitHubFailure(message: "GitHub could not load the next page of your PRs. Refresh to retry.")
            }
            cursor = next
        }
        throw GitHubFailure(message: "GitHub returned more than 1,000 open PRs. Open your PRs on GitHub to see the complete list.")
    }
}

// Directory metadata outlives its view; full PR details still belong to ReviewStore.
@MainActor @Observable final class MyPRDirectory {
    private(set) var selectedAuthor: String?
    func authorLogin(current: String) -> String { selectedAuthor ?? current }
    func selectAuthor(_ login: String, current: String) {
        let next = login.caseInsensitiveCompare(current) == .orderedSame ? nil : login
        guard next?.lowercased() != selectedAuthor?.lowercased() else { return }
        reset(); selectedAuthor = next
    }
    var items: [StackPR] = []
    var loading = false
    var failure = ""
    var search = ""
    var scrollPosition: Int?
    var loadedScope = ""
    var loadedAt: Date?
    var request = UUID()
    var lastRefresh: UUID?

    func reset() {
        selectedAuthor = nil; request = UUID(); items = []; loading = false; failure = ""; search = ""; scrollPosition = nil; loadedScope = ""; loadedAt = nil; lastRefresh = nil
    }
    func load(store: ReviewStore, repository: String, force: Bool) async {
        let author = authorLogin(current: store.login)
        let scope = store.account.lowercased() + "|" + repository.lowercased() + "|" + author.lowercased()
        guard !store.demo, !store.login.isEmpty else { items = []; loadedScope = ""; return }
        if !force, loadedScope == scope, let loadedAt, Date().timeIntervalSince(loadedAt) < 60 { return }
        let token = UUID(), expectedScope = scope
        request = token
        if loadedScope != scope { items = []; loadedAt = nil; loadedScope = scope }
        loading = true; failure = ""
        defer { if request == token { loading = false } }
        do {
            let found = try await store.client.authoredPullRequests(repository: repository, login: author)
            guard request == token, expectedScope == store.account.lowercased() + "|" + repository.lowercased() + "|" + authorLogin(current: store.login).lowercased(), !Task.isCancelled else { return }
            items = found; loadedAt = Date()
        } catch {
            guard request == token, expectedScope == store.account.lowercased() + "|" + repository.lowercased() + "|" + authorLogin(current: store.login).lowercased(), !Task.isCancelled else { return }
            failure = error.localizedDescription
            Diagnostics.shared.record("My PRs: " + error.localizedDescription)
        }
    }
}
