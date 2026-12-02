import Foundation

struct PeoplePage: Decodable, Sendable {
    struct Repository: Decodable, Sendable { let assignableUsers: GraphConnection<ReviewerSuggestion> }
    let repository: Repository?
}
struct TeamsPage: Decodable, Sendable {
    struct Organization: Decodable, Sendable {
        struct Team: Decodable, Sendable { let slug: String; let name: String }
        let teams: GraphConnection<Team>?
    }
    let organization: Organization?
}
struct DirectorySnapshot: Codable, Sendable { let people: [ReviewerSuggestion]; let teams: [ReviewerSuggestion] }
struct CombinedSearchResult: Sendable { let items: [SearchResult.Item]; let total_count: Int; let estimated: Bool }
extension GitHubClient {
    @MainActor func allPeople(repository: String) async throws -> [ReviewerSuggestion] {
        let parts = repository.split(separator: "/")
        guard parts.count == 2 else { throw GitHubFailure(message: "Choose a repository.") }
        var people: [ReviewerSuggestion] = [], after: String?
        var seen: Set<String> = []
        repeat {
            let page: PeoplePage = try await graph("query($owner:String!,$name:String!,$after:String) { repository(owner:$owner,name:$name) { assignableUsers(first:100,after:$after) { nodes { login name } pageInfo { hasNextPage endCursor } } } }", variables: ["owner": String(parts[0]), "name": String(parts[1]), "after": after as Any? ?? NSNull()])
            guard let connection = page.repository?.assignableUsers else { throw GitHubFailure(message: "Repository people are unavailable.") }
            people += connection.nodes
            if !connection.pageInfo.hasNextPage { break }
            guard let cursor = connection.pageInfo.endCursor, seen.insert(cursor).inserted, seen.count < 100 else { throw GitHubFailure(message: "Invalid people pagination cursor.") }
            after = cursor
        } while true
        return ReviewerCompletion.matches(people, excluding: []).sorted { $0.login.localizedCaseInsensitiveCompare($1.login) == .orderedAscending }
    }
    @MainActor func allTeams(owner: String) async throws -> [ReviewerSuggestion] {
        var teams: [ReviewerSuggestion] = [], after: String?
        var seen: Set<String> = []
        repeat {
            let page: TeamsPage = try await graph("query($owner:String!,$after:String) { organization: repositoryOwner(login:$owner) { ... on Organization { teams(first:100,after:$after) { nodes { slug name } pageInfo { hasNextPage endCursor } } } } }", variables: ["owner": owner, "after": after as Any? ?? NSNull()])
            guard let connection = page.organization?.teams else { return [] }
            teams += connection.nodes.map { .init(login: owner + "/" + $0.slug, name: $0.name) }
            if !connection.pageInfo.hasNextPage { break }
            guard let cursor = connection.pageInfo.endCursor, seen.insert(cursor).inserted, seen.count < 100 else { throw GitHubFailure(message: "Invalid team pagination cursor.") }
            after = cursor
        } while true
        return teams
    }
    func searchAny(_ queries: [String], page: Int) async throws -> CombinedSearchResult {
        if queries.count == 1 {
            let result = try await search(queries[0], page: page)
            return .init(items: result.items, total_count: result.total_count, estimated: false)
        }
        guard (1...20).contains(page) else { throw GitHubFailure(message: "Narrow the search to browse beyond 1,000 results.") }
        let branches = try await withThrowingTaskGroup(of: ([SearchResult.Item], Int).self) { group in
            for query in queries { group.addTask {
                var items: [SearchResult.Item] = [], total = 0
                for number in 1...page {
                    let result = try await self.search(query, page: number)
                    total = result.total_count; items += result.items
                    if number * 50 >= min(total, 1000) { break }
                }
                return (items, total)
            } }
            var output: [([SearchResult.Item], Int)] = []
            for try await branch in group { output.append(branch) }
            return output
        }
        var unique: [String: SearchResult.Item] = [:]
        for item in branches.flatMap(\.0) { unique[item.repository_url.lowercased() + "#" + String(item.number)] = item }
        let ordered = unique.values.sorted {
            if ($0.updated_at ?? "") != ($1.updated_at ?? "") { return ($0.updated_at ?? "") > ($1.updated_at ?? "") }
            if $0.number != $1.number { return $0.number > $1.number }
            return $0.repository_url < $1.repository_url
        }
        let complete = branches.allSatisfy { $0.0.count >= $0.1 }
        return .init(items: Array(ordered.dropFirst((page - 1) * 50).prefix(50)), total_count: complete ? ordered.count : branches.reduce(0) { $0 + $1.1 }, estimated: !complete)
    }
}
