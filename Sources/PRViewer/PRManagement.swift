import SwiftUI

struct ManagementAck: Decodable, Sendable {}
struct ManagedLabel: Decodable, Identifiable, Sendable {
    let name: String
    let color: String
    var id: String { name }
}
struct ManagedPull: Decodable, Sendable {
    struct Ref: Decodable, Sendable {
        struct Repo: Decodable, Sendable { let full_name: String }
        let ref: String; let sha: String; let repo: Repo?
    }
    struct AutoMerge: Decodable, Sendable { let merge_method: String }
    let number: Int; let node_id: String; let state: String; let draft: Bool
    let head: Ref; let base: Ref; let labels: [ManagedLabel]
    let merged: Bool; let mergeable: Bool?; let mergeable_state: String?
    let auto_merge: AutoMerge?
}
struct ManagedRepository: Decodable, Sendable {
    struct Permissions: Decodable, Sendable { let push: Bool }
    let default_branch: String
    let allow_merge_commit: Bool?; let allow_squash_merge: Bool?; let allow_rebase_merge: Bool?
    let allow_auto_merge: Bool?; let permissions: Permissions?
    var mergeMethods: [String] {
        [("merge", allow_merge_commit), ("squash", allow_squash_merge), ("rebase", allow_rebase_merge)].compactMap { $0.1 == true ? $0.0 : nil }
    }
}
struct ManagedRun: Decodable, Identifiable, Sendable {
    let id: Int; let name: String?; let status: String; let conclusion: String?
    let html_url: String; let run_number: Int; let run_attempt: Int?; let head_sha: String
    var failed: Bool { ["failure", "timed_out", "action_required"].contains(conclusion ?? "") }
    var pending: Bool { status != "completed" }
}
struct ManagedJob: Decodable, Identifiable, Sendable {
    struct Step: Decodable, Identifiable, Sendable {
        let number: Int; let name: String; let status: String; let conclusion: String?
        var started_at: String? = nil; var completed_at: String? = nil
        var id: Int { number }
    }
    let id: Int; let name: String; let status: String; let conclusion: String?; let html_url: String?
    let check_run_url: String?; let steps: [Step]?
}
struct ManagedAnnotation: Decodable, Sendable {
    let path: String; let start_line: Int; let annotation_level: String; let message: String; let title: String?
}
extension GitHubClient {
    static func managementPath(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")) ?? ""
    }
    func managementWrite(_ path: String, method: String = "POST", payload: [String: String]) async throws {
        let _: ManagementAck = try await request(path, method: method, body: JSONSerialization.data(withJSONObject: payload))
    }
    func managedRuns(_ pr: PullRequest) async throws -> [ManagedRun] {
        struct Page: Decodable, Sendable { let workflow_runs: [ManagedRun]; let total_count: Int }
        return try await pages { page in
            let result: Page = try await request("/repos/\(pr.repository)/actions/runs?head_sha=\(Self.managementPath(pr.head))&per_page=100&page=\(page)")
            return GitHubPage(items: result.workflow_runs, total: result.total_count)
        }
    }
    func managedJobs(repository: String, run: Int) async throws -> [ManagedJob] {
        struct Page: Decodable, Sendable { let jobs: [ManagedJob]; let total_count: Int }
        return try await pages { page in
            let result: Page = try await request("/repos/\(repository)/actions/runs/\(run)/jobs?filter=latest&per_page=100&page=\(page)")
            return GitHubPage(items: result.jobs, total: result.total_count)
        }
    }
    @MainActor func setDraft(_ draft: Bool, pull: ManagedPull) async throws {
        struct Result: Decodable, Sendable {
            struct Change: Decodable, Sendable { struct Pull: Decodable, Sendable { let id: String; let isDraft: Bool }; let pullRequest: Pull? }
            let change: Change?
        }
        let mutation = draft ? "convertPullRequestToDraft" : "markPullRequestReadyForReview"
        let result: Result = try await graph("mutation($id:ID!) { change:\(mutation)(input:{pullRequestId:$id}) { pullRequest { id isDraft } } }", variables: ["id": pull.node_id])
        guard result.change?.pullRequest?.id == pull.node_id, result.change?.pullRequest?.isDraft == draft else {
            throw GitHubFailure(message: "GitHub did not confirm the draft change. Refresh before retrying.")
        }
    }
    @MainActor func setAutoMerge(_ enabled: Bool, pull: ManagedPull, method: String) async throws {
        struct Result: Decodable, Sendable {
            struct Change: Decodable, Sendable {
                struct Pull: Decodable, Sendable {
                    struct AutoMerge: Decodable, Sendable { let enabledAt: String }
                    let id: String; let autoMergeRequest: AutoMerge?
                }
                let pullRequest: Pull?
            }
            let change: Change?
        }
        let result: Result
        if enabled {
            result = try await graph("mutation($id:ID!,$sha:GitObjectID!,$method:PullRequestMergeMethod!) { change:enablePullRequestAutoMerge(input:{pullRequestId:$id,expectedHeadOid:$sha,mergeMethod:$method}) { pullRequest { id autoMergeRequest { enabledAt } } } }", variables: ["id": pull.node_id, "sha": pull.head.sha, "method": method.uppercased()])
        } else {
            result = try await graph("mutation($id:ID!) { change:disablePullRequestAutoMerge(input:{pullRequestId:$id}) { pullRequest { id autoMergeRequest { enabledAt } } } }", variables: ["id": pull.node_id])
        }
        guard let confirmed = result.change?.pullRequest, confirmed.id == pull.node_id, (confirmed.autoMergeRequest != nil) == enabled else {
            throw GitHubFailure(message: "GitHub did not confirm the auto-merge change. Refresh before retrying.")
        }
    }
    func mergeManagedPull(repository: String, pull: ManagedPull, method: String) async throws {
        struct Result: Decodable, Sendable { let merged: Bool; let message: String }
        let result: Result = try await request("/repos/\(repository)/pulls/\(pull.number)/merge", method: "PUT", body: JSONSerialization.data(withJSONObject: ["sha": pull.head.sha, "merge_method": method]))
        guard result.merged else { throw GitHubFailure(message: result.message) }
    }
    func mergeDefaultIntoPull(repository: String, number: Int) async throws {
        let pull: ManagedPull = try await request("/repos/\(repository)/pulls/\(number)")
        let info: ManagedRepository = try await request("/repos/\(repository)")
        guard pull.state == "open", !pull.merged,
              pull.head.repo?.full_name.lowercased() == repository.lowercased(), pull.head.ref != info.default_branch else {
            throw GitHubFailure(message: "Merge from the default branch is available for open PR branches in this repository, not forks.")
        }
        struct Branch: Decodable, Sendable { struct Commit: Decodable, Sendable { let sha: String }; let commit: Commit }
        let branch: Branch = try await request("/repos/\(repository)/branches/\(Self.managementPath(info.default_branch))")
        do { try await managementWrite("/repos/\(repository)/merges", payload: ["base": pull.head.ref, "head": branch.commit.sha, "commit_message": "Merge \(info.default_branch) into \(pull.head.ref)"]) } catch {
            if error.localizedDescription.localizedCaseInsensitiveContains("conflict") || error.localizedDescription.contains("409") { throw GitHubFailure(message: "Merge aborted because of conflicts. Merge from \(info.default_branch) using a Git tool that handles conflicts, then push the resolved branch.") }
            throw error
        }
    }
    func rerunManagedCI(repository: String, run: Int? = nil, job: Int? = nil, failedOnly: Bool = false) async throws {
        let path: String
        if let job { path = "jobs/\(job)/rerun" }
        else if let run { path = "runs/\(run)/" + (failedOnly ? "rerun-failed-jobs" : "rerun") }
        else { throw GitHubFailure(message: "Choose a pipeline or job to rerun.") }
        let _: ManagementAck = try await request("/repos/\(repository)/actions/" + path, method: "POST")
    }
    func setManagedLabel(repository: String, number: Int, label: String, selected: Bool) async throws {
        let path = "/repos/\(repository)/issues/\(number)/labels"
        if !selected {
            let _: ManagementAck = try await request(path + "/" + Self.managementPath(label), method: "DELETE")
        } else {
            let _: [ManagedLabel] = try await request(path, method: "POST", body: JSONSerialization.data(withJSONObject: ["labels": [label]]))
        }
    }
    func retargetManagedPull(repository: String, number: Int, branch: String) async throws {
        guard !branch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw GitHubFailure(message: "Choose a target branch.") }
        try await managementWrite("/repos/\(repository)/pulls/\(number)", method: "PATCH", payload: ["base": branch])
    }
    func createManagedStack(repository: String, numbers: [Int]) async throws {
        guard numbers.count > 1, Set(numbers).count == numbers.count else { throw GitHubFailure(message: "A stack needs at least two different PRs.") }
        let _: APIStack = try await request("/repos/\(repository)/stacks", method: "POST", body: JSONSerialization.data(withJSONObject: ["pull_requests": numbers]))
    }
}

@MainActor @Observable final class PRManagement {
    var key = ""
    var pull: ManagedPull?
    var info: ManagedRepository?
    var labels: [ManagedLabel] = []
    var branchDirectory = RepositoryBranches()
    private var branchRepository = ""
    var branches: [String] { (branchDirectory.cached(branchRepository)?.names ?? []).filter { $0 != pull?.head.ref } }
    var branchLoading: Bool { branchDirectory.cached(branchRepository)?.loading == true }
    var branchError: String { branchDirectory.cached(branchRepository)?.error ?? "" }
    var runs: [ManagedRun] = []
    var jobs: [Int: [ManagedJob]] = [:]
    var annotations: [Int: [ManagedAnnotation]] = [:]
    var jobDetailsNotice: [Int: String] = [:]
    var stackCandidates: [Int] = []
    var nativeStack = false
    var behind: Int?
    var loading = false
    var ciLoading = false
    var working = ""
    var error = ""
    var notice = ""
    var jobLoading: Set<Int> = []
    var loaded = false
    var ciLoaded = false
    var ciHead = ""
    var ciRefreshUntil: Date?
    var awaitingRerun: Bool { ciRefreshUntil.map { $0 > Date() } == true }
    var stackLoading = false
    var stackLoaded = false
    var settingsLoading = false
    var settingsLoaded = false
    private var generation = UUID()
    private var metadataRequest = UUID()
    private var ciRequest = UUID()
    private var requestedCIHead = ""
    private var annotationLoading: Set<Int> = []
    private func priority(_ conclusion: String?, status: String) -> Int {
        if ["failure", "timed_out", "action_required"].contains(conclusion ?? "") { return 0 }
        return status != "completed" ? 1 : 2
    }
    func reset(_ id: String) {
        generation = UUID(); metadataRequest = UUID(); ciRequest = UUID(); requestedCIHead = ""; annotationLoading = []; key = id; pull = nil; info = nil; labels = []; runs = []; jobs = [:]; annotations = [:]; jobDetailsNotice = [:]
        stackCandidates = []; nativeStack = false; behind = nil; loaded = false; ciLoaded = false; ciHead = ""; ciRefreshUntil = nil; stackLoading = false; stackLoaded = false; settingsLoading = false; settingsLoaded = false; error = ""; notice = ""; loading = false; ciLoading = false; jobLoading = []
    }
    func load(_ pr: PullRequest, client: GitHubClient, force: Bool = false) async {
        guard pr.number > 0, pr.head != "demo" else { return }
        if key != pr.id { reset(pr.id) }
        guard force || (!loading && !loaded) else { return }
        let token = generation, request = UUID()
        metadataRequest = request; loading = true; error = ""
        defer { if generation == token && metadataRequest == request { loading = false } }
        do {
            async let p: ManagedPull = client.request("/repos/\(pr.repository)/pulls/\(pr.number)")
            async let r: ManagedRepository = client.request("/repos/\(pr.repository)")
            let (detail, repository) = try await (p, r)
            guard generation == token, metadataRequest == request, !Task.isCancelled else { return }
            pull = detail; info = repository; loaded = true
            if detail.head.repo?.full_name.lowercased() == pr.repository.lowercased() {
                struct Compare: Decodable, Sendable { let behind_by: Int }
                do {
                    let comparison: Compare = try await client.request("/repos/\(pr.repository)/compare/\(GitHubClient.managementPath(repository.default_branch))...\(detail.head.sha)")
                    if generation == token && metadataRequest == request && !Task.isCancelled { behind = comparison.behind_by }
                } catch { if generation == token && metadataRequest == request && !Task.isCancelled { notice = "Couldn’t check distance from \(repository.default_branch): \(error.localizedDescription)" } }
            }
        } catch { if generation == token && metadataRequest == request && !Task.isCancelled { self.error = error.localizedDescription } }
    }
    func loadSettings(_ pr: PullRequest, client: GitHubClient) async {
        guard !settingsLoading, !settingsLoaded else { return }
        let token = generation; settingsLoading = true
        defer { if generation == token { settingsLoading = false } }
        do {
            let found: [ManagedLabel] = try await client.all("/repos/\(pr.repository)/labels")
            guard generation == token, key == pr.id, !Task.isCancelled else { return }
            labels = found; settingsLoaded = true
        } catch { if generation == token { self.error = error.localizedDescription } }
    }
    func findBranches(_ prefix: String, pr: PullRequest, client: GitHubClient, force: Bool = false) async {
        branchRepository = pr.repository
        await branchDirectory.refresh(pr.repository, client: client, force: force)
    }
    func loadCI(_ pr: PullRequest, client: GitHubClient, force: Bool = false) async {
        guard key == pr.id, force || !ciLoaded || ciHead != pr.head else { return }
        guard !ciLoading || requestedCIHead != pr.head else { return }
        let token = generation, request = UUID()
        let changedHead = requestedCIHead != pr.head
        ciRequest = request; requestedCIHead = pr.head; ciLoading = true
        // All dependent requests belong to this attempt, not merely this PR number.
        jobs = [:]; annotations = [:]; jobDetailsNotice = [:]; jobLoading = []; annotationLoading = []
        if changedHead { runs = []; ciLoaded = false; ciRefreshUntil = nil }
        defer { if generation == token && ciRequest == request { ciLoading = false } }
        do {
            let found = try await client.managedRuns(pr)
            guard generation == token, ciRequest == request, !Task.isCancelled else { return }
            if awaitingRerun && (found.contains(where: \.pending) || found.contains { next in runs.contains { $0.id == next.id && $0.run_attempt != next.run_attempt } }) { ciRefreshUntil = nil }
            runs = found.sorted { priority($0.conclusion, status: $0.status) < priority($1.conclusion, status: $1.status) }; ciLoaded = true; ciHead = pr.head
        } catch { if generation == token && ciRequest == request && !Task.isCancelled { self.error = error.localizedDescription } }
    }
    func loadJobs(_ run: Int, pr: PullRequest, client: GitHubClient) async {
        guard key == pr.id, jobs[run] == nil, !jobLoading.contains(run) else { return }
        let token = generation, request = ciRequest; jobLoading.insert(run)
        defer { if generation == token && ciRequest == request { jobLoading.remove(run) } }
        do {
            let found = try await client.managedJobs(repository: pr.repository, run: run)
            guard generation == token, !Task.isCancelled else { return }
            guard ciRequest == request else { return }
            jobs[run] = found.sorted { priority($0.conclusion, status: $0.status) < priority($1.conclusion, status: $1.status) }
        } catch { if generation == token && ciRequest == request && !Task.isCancelled { self.error = error.localizedDescription } }
    }
    func loadAnnotations(_ job: ManagedJob, pr: PullRequest, client: GitHubClient) async {
        guard key == pr.id, annotations[job.id] == nil, !annotationLoading.contains(job.id) else { return }
        let token = generation, request = ciRequest
        annotationLoading.insert(job.id)
        defer { if generation == token && ciRequest == request { annotationLoading.remove(job.id) } }
        do {
            var found: [ManagedAnnotation] = []
            if let raw = job.check_run_url, let url = URL(string: raw), url.host == "api.github.com", url.path.hasPrefix("/repos/\(pr.repository)/check-runs/") {
                found = try await client.all(url.path + "/annotations")
            }
            if generation == token, ciRequest == request, !Task.isCancelled { annotations[job.id] = found }
        } catch { if generation == token && ciRequest == request && !Task.isCancelled {
            jobDetailsNotice[job.id] = "Failure details unavailable: " + error.localizedDescription
        } }
    }
    func discoverStack(_ pr: PullRequest, client: GitHubClient, force: Bool = false) async {
        guard !stackLoading, force || !stackLoaded else { return }
        let token = generation; stackLoading = true
        defer { if generation == token { stackLoading = false } }
        do {
            async let stacks: [APIStack]? = try? client.all("/repos/\(pr.repository)/stacks?pull_request=\(pr.number)")
            async let chain = client.branchStack(repository: pr.repository, number: pr.number)
            let result = try await (stacks, chain)
            guard generation == token, !Task.isCancelled else { return }
            nativeStack = (result.0 ?? []).contains { $0.pull_requests.contains { $0.number == pr.number } }
            stackCandidates = result.1; stackLoaded = true
        } catch { if generation == token { self.error = error.localizedDescription } }
    }
    func perform(_ title: String, pr: PullRequest, store: ReviewStore, action: () async throws -> Void) async -> Bool {
        guard working.isEmpty, !store.posting, key == pr.id else { return false }
        let token = generation, connection = store.connectionID
        working = title; store.posting = true; error = ""; notice = ""
        defer { working = ""; store.posting = false }
        do {
            try await store.validateActiveAccount()
            guard generation == token, store.connectionID == connection, !Task.isCancelled else { throw CancellationError() }
            try await action()
            guard generation == token, store.connectionID == connection else { return false }
            notice = title + " complete"
            await load(pr, client: store.client, force: true)
            if pull?.merged == true { store.clearLocalReview(prID: pr.id) }
            return true
        } catch {
            if generation == token { self.error = error.localizedDescription; Diagnostics.shared.record(title + ": " + error.localizedDescription) }
            return false
        }
    }
}

