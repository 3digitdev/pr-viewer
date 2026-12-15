import SwiftUI

struct APIStack: Decodable, Sendable {
    struct Member: Decodable, Sendable { let number: Int }
    let number: Int
    let open: Bool?
    let pull_requests: [Member] // GitHub order: base to top.
}
struct StackPR: Decodable, Identifiable, Sendable {
    struct Count: Decodable, Sendable { let totalCount: Int }
    struct Threads: Decodable, Sendable {
        struct Node: Decodable, Sendable { let isResolved: Bool }
        let totalCount: Int; let nodes: [Node]
    }
    struct Commits: Decodable, Sendable {
        struct Node: Decodable, Sendable {
            struct Commit: Decodable, Sendable {
                struct Rollup: Decodable, Sendable { let state: String }
                let statusCheckRollup: Rollup?
            }
            let commit: Commit
        }
        let nodes: [Node]
    }
    let number: Int; let title: String; let state: String; let isDraft: Bool
    var reviewDecision: String?; let headRefOid: String
    let comments: Count; let reviewThreads: Threads; let commits: Commits
    var additions: Int? = nil; var deletions: Int? = nil; var changedFiles: Int? = nil
    var createdAt: String? = nil; var headRefName: String? = nil; var baseRefName: String? = nil
    var id: Int { number }
    var ci: String { commits.nodes.first?.commit.statusCheckRollup?.state ?? "NONE" }
    var reviewLabel: String {
        switch reviewDecision {
        case "APPROVED": return "Approved"
        case "CHANGES_REQUESTED": return "Changes requested"
        case "REVIEW_REQUIRED": return "Review required"
        default: return "Not reviewed"
        }
    }
    var publication: String { state == "MERGED" ? "Merged" : state == "CLOSED" ? "Closed" : isDraft ? "Draft" : "Published" }
    func pull(repository: String) -> PullRequest {
        PullRequest(number: number, repository: repository, title: title, author: "", requested: false, files: [], head: headRefOid, base: baseRefName ?? "main", additions: additions, deletions: deletions, createdAt: createdAt)
    }
}
struct StackSnapshot: Sendable {
    let members: [StackPR]
    let source: String
    let loadedAt: Date
    func neighbor(of number: Int, offset: Int) -> StackPR? {
        guard let index = members.firstIndex(where: { $0.number == number }), members.indices.contains(index + offset) else { return nil }
        return members[index + offset]
    }
}
enum StackDetection {
    // Graphite's navigation comment lists top-to-base. Validate every row's
    // repository/PR URL, then reverse it into the base-to-top order used by the UI.
    static func graphiteNumbers(_ body: String?, repository: String, including number: Int) -> [Int] {
        guard let body,
              body.contains("This stack of pull requests is managed by"),
              body.contains("<!-- Current dependencies on/for this PR:") else { return [] }
        let row = try! NSRegularExpression(pattern: #"^\s*[-*+]\s+(?:\*\*|\[)?#([0-9]+)"#)
        let link = try! NSRegularExpression(pattern: #"https://app\.graphite\.(?:com|dev)/github/pr/[^\s<>"')]+"#)
        var result: [Int] = [], seen: Set<Int> = []
        for line in body.components(separatedBy: .newlines) {
            let ns = line as NSString
            guard let match = row.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { continue }
            guard let id = Int(ns.substring(with: match.range(at: 1))), id > 0,
                  let urlMatch = link.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)),
                  let url = URL(string: ns.substring(with: urlMatch.range).replacingOccurrences(of: "&amp;", with: "&")) else { return [] }
            let parts = url.path.split(separator: "/").map(String.init)
            guard parts.count == 5, (parts[2] + "/" + parts[3]).lowercased() == repository.lowercased(),
                  Int(parts[4]) == id, seen.insert(id).inserted else { return [] }
            result.append(id)
        }
        guard result.count > 1, result.contains(number) else { return [] }
        return result.reversed()
    }
    // Only explicit Stack: lists, never arbitrary related-PR links or title guesses.
    static func describedNumbers(_ body: String?, including number: Int) -> [Int] {
        guard let body else { return [] }
        for line in body.components(separatedBy: .newlines) {
            let text = line.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "**", with: "")
            guard text.range(of: "^(?:[-*]\\s*)?stack\\s*:", options: [.regularExpression, .caseInsensitive]) != nil else { continue }
            let regex = try! NSRegularExpression(pattern: "(?:#|/pull/)([0-9]+)")
            let ns = text as NSString
            var seen = Set<Int>()
            let numbers = regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { Int(ns.substring(with: $0.range(at: 1))) }.filter { $0 > 0 && seen.insert($0).inserted }
            if numbers.count > 1 && numbers.contains(number) { return numbers }
        }
        return []
    }
}
extension GitHubClient {
    func graphiteStack(repository: String, number: Int) async throws -> [Int] {
        struct Comment: Decodable, Sendable { let body: String; let updated_at: String? }
        let comments: [Comment] = try await all("/repos/\(repository)/issues/\(number)/comments")
        let newest = comments.enumerated().sorted {
            let a = $0.element.updated_at ?? "", b = $1.element.updated_at ?? ""
            return a == b ? $0.offset > $1.offset : a > b
        }
        for comment in newest {
            let numbers = StackDetection.graphiteNumbers(comment.element.body, repository: repository, including: number)
            if numbers.count > 1 { return numbers }
        }
        return []
    }
    func referencedStack(repository: String, number: Int) async throws -> [Int] {
        struct Results: Decodable, Sendable {
            struct Item: Decodable, Sendable { let number: Int; let body: String? }
            let items: [Item]
        }
        var query = URLComponents()
        query.queryItems = [URLQueryItem(name: "q", value: "repo:\(repository) is:pr is:open in:body \"\(number)\""), URLQueryItem(name: "per_page", value: "100")]
        let results: Results = try await request("/search/issues?" + (query.percentEncodedQuery ?? ""))
        let candidates = results.items.compactMap { item -> [Int]? in
            let numbers = StackDetection.describedNumbers(item.body, including: number)
            return numbers.contains(item.number) ? numbers : nil
        }
        // Conflicting declarations are ambiguous; don't invent a stack.
        guard let first = candidates.first, candidates.allSatisfy({ $0 == first }) else { return [] }
        return first
    }
    @MainActor func stackMembers(repository: String, numbers: [Int]) async throws -> [StackPR] {
        struct Result: Decodable, Sendable { let repository: [String: StackPR?]? }
        let parts = repository.split(separator: "/")
        guard parts.count == 2 else { throw GitHubFailure(message: "Invalid stack repository.") }
        let fields = "number title state isDraft reviewDecision headRefOid comments { totalCount } reviewThreads(first:100) { totalCount nodes { isResolved } } commits(last:1) { nodes { commit { statusCheckRollup { state } } } }"
        var members: [StackPR] = []
        for start in stride(from: 0, to: numbers.count, by: 20) {
            let batch = Array(numbers.dropFirst(start).prefix(20))
            let aliases = batch.map { "pr\($0): pullRequest(number:\($0)) { \(fields) }" }.joined(separator: "\n")
            let result: Result = try await graph("query($owner:String!,$name:String!) { repository(owner:$owner,name:$name) { \(aliases) } }", variables: ["owner": String(parts[0]), "name": String(parts[1])])
            for number in batch {
                guard let value = result.repository?["pr\(number)"] ?? nil else { throw GitHubFailure(message: "Stack PR #\(number) is unavailable.") }
                members.append(value)
            }
        }
        return members
    }
}
extension ReviewStore {
    func stackKey(_ pr: PullRequest) -> String { account.lowercased() + "|" + pr.id.lowercased() }
    func stack(_ pr: PullRequest) -> StackSnapshot? { stackCache[stackKey(pr)] }
    func loadStack(_ pr: PullRequest, force: Bool = false) async {
        guard !demo, pr.number > 0, pr.head != "demo" else { return }
        let key = stackKey(pr), accountScope = account.lowercased(), epoch = detailEpoch
        guard !loadingStacks.contains(key) else { return }
        if !force, let cached = stackCache[key], Date().timeIntervalSince(cached.loadedAt) < 60 { return }
        loadingStacks.insert(key); stackErrors[key] = nil
        defer { if epoch == detailEpoch { loadingStacks.remove(key) } }
        do {
            var stacks: [APIStack] = [], nativeFailure: Error?
            do { stacks = try await client.request("/repos/\(pr.repository)/stacks?pull_request=\(pr.number)&per_page=100") }
            catch { nativeFailure = error }
            let native = stacks.first { $0.pull_requests.contains { $0.number == pr.number } }
            var numbers = native?.pull_requests.map(\.number) ?? StackDetection.describedNumbers(pr.descriptionText, including: pr.number)
            var source = native.map { "GitHub stack #\($0.number)" } ?? "Description stack"
            if numbers.count < 2 {
                numbers = try await client.graphiteStack(repository: pr.repository, number: pr.number)
                if numbers.count > 1 { source = "Graphite stack" }
            }
            if numbers.count < 2 { numbers = try await client.referencedStack(repository: pr.repository, number: pr.number) }
            if numbers.count < 2 {
                numbers = try await client.branchStack(repository: pr.repository, number: pr.number)
                if numbers.count > 1 { source = "Branch stack" }
            }
            if numbers.count < 2, let nativeFailure { throw nativeFailure }
            let members = numbers.count > 1 ? try await client.stackMembers(repository: pr.repository, numbers: numbers) : []
            let snapshot = StackSnapshot(members: members, source: source, loadedAt: Date())
            guard account.lowercased() == accountScope, epoch == detailEpoch else { return }
            for member in members { setReviewDecision(member.reviewDecision, for: member.pull(repository: pr.repository)) }
            stackCache[key] = snapshot
            for member in members { stackCache[stackKey(member.pull(repository: pr.repository))] = snapshot }
            preloadStack(pr, snapshot: snapshot)
        } catch {
            guard account.lowercased() == accountScope, epoch == detailEpoch else { return }
            stackErrors[key] = error.localizedDescription
            Diagnostics.shared.record("Stack discovery: " + error.localizedDescription)
        }
    }
}
struct StackView: View {
    @Bindable var store: ReviewStore
    let pr: PullRequest
    let open: (Int, String) -> Void
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(store.stack(pr)?.source ?? "Stack").fontWeight(.medium)
                Spacer()
                if store.loadingStacks.contains(store.stackKey(pr)) { ProgressView().controlSize(.small) }
                Button("Refresh", systemImage: "arrow.clockwise") { Task { await store.loadStack(pr, force: true) } }
                    .disabled(store.loadingStacks.contains(store.stackKey(pr)))
            }.padding(12)
            Divider()
            if let error = store.stackErrors[store.stackKey(pr)] { Text(error).foregroundStyle(.red).padding() }
            ScrollView {
                LazyVStack(spacing: 10) {
                    let members = store.stack(pr)?.members ?? []
                    ForEach(Array(members.enumerated()), id: \.element.id) { index, member in
                        let indent = CGFloat(min(index, 6)) * 20
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 6) {
                                Text("\(index + 1)/\(members.count)").monospacedDigit()
                                if index == 0 {
                                    Text("Base")
                                } else {
                                    Image(systemName: "arrow.turn.down.right")
                                    Text("Builds on #\(String(members[index - 1].number))")
                                }
                                if index == members.count - 1 { Text("· Top") }
                            }
                            .font(TextAppearance.font(.stack, offset: -1)).foregroundStyle(AppTheme.secondary)
                            StackMemberCard(store: store, repository: pr.repository, member: member, current: member.number == pr.number, open: open)
                        }
                        .padding(.leading, indent)
                        .overlay(alignment: .topLeading) {
                            if index > 0 {
                                Path { path in
                                    path.move(to: CGPoint(x: indent - 12, y: -10))
                                    path.addLine(to: CGPoint(x: indent - 12, y: 8))
                                    path.addLine(to: CGPoint(x: indent - 3, y: 8))
                                }
                                .stroke(AppTheme.secondary.opacity(0.45), style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round))
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                            }
                        }
                    }
                }.padding(16)
            }
        }
    }
}
private struct StackMemberCard: View {
    @Bindable var store: ReviewStore
    let repository: String
    let member: StackPR
    let current: Bool
    let open: (Int, String) -> Void
    @State private var comments = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("#\(String(member.number))  " + member.title).font(TextAppearance.font(.stack, weight: .semibold)).multilineTextAlignment(.leading)
                Spacer()
                if current { Text("Current").font(TextAppearance.font(.stack, offset: -1)).foregroundStyle(AppTheme.success) }
                Text(member.publication).font(TextAppearance.font(.stack, offset: -1)).foregroundStyle(AppTheme.secondary)
            }.allowsHitTesting(false)
            HStack(spacing: 16) {
                Label(member.ci == "NONE" ? "No CI" : "CI: " + member.ci.replacingOccurrences(of: "_", with: " ").capitalized,
                      systemImage: member.ci == "SUCCESS" ? "checkmark.circle" : ["FAILURE", "ERROR"].contains(member.ci) ? "xmark.circle" : "clock")
                    .foregroundStyle(member.ci == "SUCCESS" ? AppTheme.success : ["FAILURE", "ERROR"].contains(member.ci) ? .red : AppTheme.secondary)
                    .allowsHitTesting(false)
                Label(member.reviewLabel, systemImage: member.reviewDecision == "APPROVED" ? "checkmark.seal" : "person.crop.circle")
                    .allowsHitTesting(false)
                Spacer()
                Button { comments.toggle() } label: {
                    Label("\(member.comments.totalCount) comments · \(member.reviewThreads.totalCount) threads", systemImage: "bubble.left.and.bubble.right")
                }
                .disabled(member.comments.totalCount == 0 && member.reviewThreads.totalCount == 0)
            }.font(TextAppearance.font(.stack, offset: -1))
            if comments { StackComments(store: store, pr: member.pull(repository: repository)) }
        }.padding(12)
            .background {
                // A separate background button makes the entire card actionable
                // without nesting the comments controls inside another button.
                Button { open(member.number, "Stack") } label: {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(current ? AppTheme.selected : AppTheme.subtle)
                        .contentShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open PR #\(String(member.number)): " + member.title)

            }
    }
}
struct StackIssueComment: Decodable, Identifiable { let id: Int; let body: String; let user: APIUser; let html_url: String }
private struct StackComments: View {
    @Bindable var store: ReviewStore
    let pr: PullRequest
    @State private var issueComments: [StackIssueComment] = []
    @State private var loading = true
    @State private var error = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if loading { ProgressView("Loading comments…") }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            ForEach(issueComments) { comment in
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Text(store.authorLabel(comment.user.login)).fontWeight(.medium); Spacer(); Link("GitHub", destination: URL(string: comment.html_url)!) }
                    MarkdownComment(comment.body)
                }.padding(12).background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 6))
            }
            ForEach(store.threads[pr.id] ?? []) { thread in
                ReviewThreadCard(store: store, pr: pr, thread: thread, showContext: true)
            }
            if let threadError = store.threadErrors[pr.id] { Text(threadError).foregroundStyle(.red) }
        }.task {
            let key = store.stackKey(pr), epoch = store.detailEpoch
            if let cached = store.stackCommentCache[key] { issueComments = cached.comments; loading = false }
            if store.stackCommentCache[key].map({ Date().timeIntervalSince($0.loadedAt) < 60 }) != true {
                do {
                    let found: [StackIssueComment] = try await store.client.all("/repos/\(pr.repository)/issues/\(pr.number)/comments")
                    guard epoch == store.detailEpoch, !Task.isCancelled else { return }
                    if store.stackCommentCache.count >= 30 { store.stackCommentCache.removeAll() }
                    store.stackCommentCache[key] = (found, Date()); issueComments = found
                } catch { self.error = error.localizedDescription }
            }
            if store.threads[pr.id] == nil { await store.loadThreads(pr) }
            loading = false
        }
    }
}

struct StackPosition: Codable, Equatable, Sendable {
    let position: Int
    let count: Int
    var label: String { "\(position)/\(count)" }
    static func positions(in stacks: [APIStack]) -> [Int: Self] {
        var values: [Int: Self] = [:]
        for stack in stacks where stack.open != false && stack.pull_requests.count > 1 {
            for (index, member) in stack.pull_requests.enumerated() where values[member.number] == nil {
                values[member.number] = Self(position: index + 1, count: stack.pull_requests.count)
            }
        }
        return values
    }
}
extension ReviewStore {
    func stackPosition(_ pr: PullRequest) -> StackPosition? {
        if let snapshot = stack(pr), snapshot.members.count > 1,
           let index = snapshot.members.firstIndex(where: { $0.number == pr.number }) {
            return StackPosition(position: index + 1, count: snapshot.members.count)
        }
        if let position = stackPositions[stackKey(pr)] { return position }
        let described = StackDetection.describedNumbers(pr.descriptionText, including: pr.number)
        guard let index = described.firstIndex(of: pr.number) else { return nil }
        return StackPosition(position: index + 1, count: described.count)
    }
    func preloadStackPositions(repository: String, force: Bool = false) async {
        guard !demo else { return }
        let accountScope = account.lowercased()
        let scope = accountScope + "|" + repository.lowercased()
        guard force || !stackDirectoryScopes.contains(scope) else { return }
        stackDirectoryScopes.insert(scope)
        let request = UUID(), connection = connectionID
        stackDirectoryRequests[scope] = request
        let preference = "stackPositions.v1." + scope
        func publish(_ positions: [Int: StackPosition]) {
            let prefix = scope + "#"
            stackPositions = stackPositions.filter { !$0.key.hasPrefix(prefix) }
            for (number, value) in positions { stackPositions[prefix + String(number)] = value }
        }
        if let data = UserDefaults.standard.data(forKey: preference), let cached = try? JSONDecoder().decode([Int: StackPosition].self, from: data) { publish(cached) }
        do {
            let stacks: [APIStack] = try await client.all("/repos/\(repository)/stacks")
            guard account.lowercased() == accountScope, connectionID == connection, stackDirectoryRequests[scope] == request, !Task.isCancelled else { return }
            let positions = StackPosition.positions(in: stacks)
            publish(positions)
            if let data = try? JSONEncoder().encode(positions) { UserDefaults.standard.set(data, forKey: preference) }
        } catch {
            guard connectionID == connection, stackDirectoryRequests[scope] == request else { return }
            stackDirectoryScopes.remove(scope)
            Diagnostics.shared.record("Stack directory: " + error.localizedDescription)
        }
    }
}
