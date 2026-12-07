import Foundation
import SwiftUI

// Deliberately return older responses after newer ones. No live GitHub writes.
final class AuditProtocol: URLProtocol, @unchecked Sendable {
    enum Mode { case metadata, ci, unconfirmed, identity, directory }
    private static let lock = NSLock()
    nonisolated(unsafe) private static var mode: Mode = .metadata
    nonisolated(unsafe) private static var count = 0
    private let stateLock = NSLock()
    private var stopped = false
    static func reset(_ value: Mode) { lock.withLock { mode = value; count = 0 } }
    static var requests: Int { lock.withLock { count } }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let (mode, call) = Self.lock.withLock { Self.count += 1; return (Self.mode, Self.count) }
        let path = request.url!.path
        let payload: [String: Any]
        var delay = 0.01
        switch mode {
        case .metadata:
            delay = call == 1 ? 0.15 : 0.01
            payload = ["data": ["repository": ["pullRequests": ["nodes": [["number": call, "title": "Version \(call)", "author": ["login": "author"], "additions": 1, "deletions": 0, "createdAt": "2026-12-01T00:00:00Z"]], "pageInfo": ["hasNextPage": false, "endCursor": NSNull()]]]]]
        case .ci:
            if path.hasSuffix("/jobs") {
                delay = 0.15
                payload = ["total_count": 1, "jobs": [["id": 13, "name": "Tests", "status": "completed", "conclusion": "failure"]]]
            } else {
                let head = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!.queryItems!.first { $0.name == "head_sha" }!.value!
                delay = head == "old" ? 0.15 : 0.01
                payload = ["total_count": 1, "workflow_runs": [["id": head == "old" ? 1 : 2, "name": head, "status": "completed", "conclusion": "success", "html_url": "https://github.com/owner/repo/actions/runs/2", "run_number": 2, "head_sha": head]]]
            }
        case .unconfirmed: payload = ["data": ["change": NSNull()]]
        case .identity: payload = ["login": "another-user"]
        case .directory:
            payload = ["data": ["search": ["nodes": [["number": 10, "title": "Owned PR", "state": "OPEN", "isDraft": false, "headRefOid": "head", "comments": ["totalCount": 1], "reviewThreads": ["totalCount": 0, "nodes": []], "commits": ["nodes": []]]], "pageInfo": ["hasNextPage": false, "endCursor": NSNull()]]]]
        }
        let data = try! JSONSerialization.data(withJSONObject: payload)
        DispatchQueue.global().asyncAfter(deadline: .now() + delay) { [self] in
            guard !stateLock.withLock({ stopped }) else { return }
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() { stateLock.withLock { stopped = true } }
}
func auditClient(_ mode: AuditProtocol.Mode) -> GitHubClient {
    AuditProtocol.reset(mode)
    let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [AuditProtocol.self]
    return GitHubClient(token: "test-only-token", session: URLSession(configuration: config))
}

@MainActor func latestDirectoryRefreshWins() async throws {
    let api = auditClient(.metadata); defer { api.session.invalidateAndCancel() }
    let store = ReviewStore(client: api, automaticallyPreloadDirectory: false)
    store.demo = false; store.login = "audit-user"
    let key = "quickPRs.v1.audit-user:audit/repo"
    let saved = UserDefaults.standard.object(forKey: key)
    defer { if let saved { UserDefaults.standard.set(saved, forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) } }
    let older = Task { await store.preloadPRs("audit/repo", force: true) }
    try await Task.sleep(for: .milliseconds(30))
    await store.preloadPRs("audit/repo", force: true)
    await older.value
    precondition(store.quickPRs.map(\.number) == [2] && !store.quickPRLoading)
    let late = Task { await store.preloadPRs("audit/repo", force: true) }
    store.resetConnectionState()
    await late.value
    // This task may start after the reset; explicitly test an already-running one below.
    let pending = Task { await store.preloadPRs("audit/repo", force: true) }
    try await Task.sleep(for: .milliseconds(2))
    store.resetConnectionState()
    await pending.value
    precondition(store.quickPRs.isEmpty && !store.quickPRLoading)
}
@MainActor func connectionResetEvictsEveryDetailDomain() {
    let store = ReviewStore(automaticallyPreloadDirectory: false)
    let pr = PullRequest(number: 1, repository: "owner/repo", title: "PR", author: "author", requested: false, files: [], head: "head")
    store.openedPR = pr; store.activeDetailID = pr.id
    store.directoryEntries = [.init(login: "author", name: "Display name")]
    store.quickPRs = [.init(number: 1, title: "PR", author: "author")]
    store.stackPositions["old"] = .init(position: 1, count: 2)
    store.stackDirectoryScopes.insert("old")
    store.stackCache["old"] = .init(members: [], source: "old", loadedAt: Date())
    store.ciCache["old"] = .init(checks: [], warning: "old", loadedAt: Date())
    store.myReviews["old"] = "APPROVED"
    store.reviewDecisions[store.stackKey(pr)] = "APPROVED"
    let connection = store.connectionID, epoch = store.detailEpoch
    store.resetConnectionState()
    precondition(store.connectionID != connection && store.detailEpoch != epoch)
    precondition(store.reviewDecisions.isEmpty)
    precondition(store.openedPR == nil && store.activeDetailID == nil && store.ciCache.isEmpty && store.stackCache.isEmpty && store.myReviews.isEmpty)
    precondition(store.quickPRs.isEmpty && store.directoryEntries.isEmpty && store.authorNames.isEmpty && store.stackPositions.isEmpty && store.stackDirectoryScopes.isEmpty)
}
@MainActor func managementRejectsOldCommitAndAttemptResponses() async throws {
    let api = auditClient(.ci); defer { api.session.invalidateAndCancel() }
    let model = PRManagement()
    let old = PullRequest(number: 1, repository: "owner/repo", title: "PR", author: "author", requested: false, files: [], head: "old")
    var latest = old; latest.head = "new"
    model.reset(old.id)
    let pending = Task { await model.loadCI(old, client: api) }
    try await Task.sleep(for: .milliseconds(20))
    await model.loadCI(latest, client: api)
    await pending.value
    precondition(model.runs.first?.head_sha == "new" && model.ciHead == "new" && !model.ciLoading)
    let oldJobs = Task { await model.loadJobs(2, pr: latest, client: api) }
    try await Task.sleep(for: .milliseconds(20))
    await model.loadCI(latest, client: api, force: true)
    await oldJobs.value
    precondition(model.jobs.isEmpty && model.jobLoading.isEmpty)
    await model.loadJobs(2, pr: latest, client: api)
    precondition(model.jobs[2]?.count == 1)
}
@MainActor func managementRequiresConfirmedChangesAndExclusiveSubmission() async throws {
    let api = auditClient(.unconfirmed); defer { api.session.invalidateAndCancel() }
    let pull = try JSONDecoder().decode(ManagedPull.self, from: Data(#"{"number":1,"node_id":"PR_test","state":"open","draft":false,"head":{"ref":"topic","sha":"sha","repo":{"full_name":"owner/repo"}},"base":{"ref":"main","sha":"base","repo":{"full_name":"owner/repo"}},"labels":[],"merged":false}"#.utf8))
    do { try await api.setDraft(true, pull: pull); preconditionFailure("Null change must fail") } catch {}
    do { try await api.setAutoMerge(true, pull: pull, method: "merge"); preconditionFailure("Null auto-merge must fail") } catch {}
    let store = ReviewStore(client: api, automaticallyPreloadDirectory: false)
    store.demo = false; store.login = "reviewer"; store.posting = true
    let model = PRManagement(); model.reset("owner/repo#1")
    let pr = PullRequest(number: 1, repository: "owner/repo", title: "PR", author: "author", requested: false, files: [])
    let skipped = await model.perform("Concurrent change", pr: pr, store: store) { preconditionFailure("Concurrent write must not run") }
    precondition(!skipped && store.posting)
    store.posting = false
    store.localRepository = .init(path: "/tmp", name: "owner/repo")
    AuditProtocol.reset(.identity)
    let mismatch = await model.perform("Changed CLI account", pr: pr, store: store) { preconditionFailure("Wrong-account write must not run") }
    precondition(!mismatch && model.error.contains("account changed") && !store.posting)
}
@MainActor func myPRDirectorySurvivesViewRecreation() async {
    let api = auditClient(.directory); defer { api.session.invalidateAndCancel() }
    let store = ReviewStore(client: api, automaticallyPreloadDirectory: false); store.demo = false; store.login = "reviewer"
    let model = MyPRDirectory()
    await model.load(store: store, repository: "owner/repo", force: false)
    model.search = "Owned"; model.scrollPosition = 10
    await model.load(store: store, repository: "owner/repo", force: false)
    precondition(AuditProtocol.requests == 1 && model.items.count == 1 && model.search == "Owned" && model.scrollPosition == 10)
    model.selectAuthor("colleague", current: store.login)
    precondition(model.items.isEmpty && model.search.isEmpty && model.scrollPosition == nil && model.authorLogin(current: store.login) == "colleague")
    await model.load(store: store, repository: "owner/repo", force: false)
    precondition(AuditProtocol.requests == 2 && model.loadedScope.hasSuffix("|colleague"))
    model.selectAuthor("reviewer", current: store.login)
    await model.load(store: store, repository: "owner/repo", force: false)
    precondition(AuditProtocol.requests == 3 && model.selectedAuthor == nil && model.loadedScope.hasSuffix("|reviewer"))
    model.selectAuthor("colleague", current: store.login)
    model.reset()
    precondition(model.items.isEmpty && model.search.isEmpty && model.scrollPosition == nil && model.selectedAuthor == nil)
    precondition(WorkspaceLocation.myPRList.view == .mine && !WorkspaceLocation.myPRList.showsDetail)
    precondition(WorkspaceLocation.myPRDetail.view == .mine && WorkspaceLocation.myPRDetail.showsDetail)
}
@MainActor func syntaxRevisionPreservesSemanticsAndInvalidatesCopies() {
    let a = ChangedFile(id: "file.ex", lines: [.init(id: 1, old: nil, new: 1, text: "hello", kind: .added)])
    let identical = ChangedFile(id: "file.ex", lines: a.lines)
    precondition(a == identical && Set([a, identical]).count == 1)
    var copy = a
    precondition(copy.syntaxRevision == a.syntaxRevision)
    precondition(CodeGem.highlighted(copy, side: "RIGHT").count == 1)
    copy.newSource = "\"\"\"\nhello\n\"\"\""
    precondition(copy.syntaxRevision != a.syntaxRevision && copy != a)
    precondition(CodeGem.highlighted(copy, side: "RIGHT").isEmpty)
    precondition(CodeGem.highlighted(a, side: "RIGHT").count == 1)
}
func largeFileTreeRetainsOrderingAndCollapse() {
    let paths = (0..<2000).map { "api/group\($0 % 50)/nested/file\($0).ex" }
    let rows = FileTreeEntry.rows(paths: paths, collapsed: [])
    precondition(rows.filter { !$0.folder }.count == 2000 && rows.first?.id == "api")
    let collapsed = FileTreeEntry.rows(paths: paths, collapsed: ["api/group1"])
    precondition(!collapsed.contains { $0.id.hasPrefix("api/group1/") })
    precondition(collapsed.filter { !$0.folder }.count == 1960)
}
func commandsCancelTheirSubprocesses() async throws {
    let start = Date()
    let pending = Task { try await Commands.run("/bin/sleep", ["10"]) }
    try await Task.sleep(for: .milliseconds(50)); pending.cancel()
    do { _ = try await pending.value; preconditionFailure("Cancellation must propagate") } catch is CancellationError {}
    precondition(Date().timeIntervalSince(start) < 3)
}
func boundedPagesNeverReportPartialSuccess() async throws {
    let api = GitHubClient(token: "not-used")
    do {
        let _: [Int] = try await api.pages { _ in GitHubPage(items: [], total: 2) }
        preconditionFailure("Missing results must fail")
    } catch { precondition(error.localizedDescription.contains("incomplete")) }
    do {
        let _: [Int] = try await api.pages { page in GitHubPage(items: [page], total: 101) }
        preconditionFailure("Pagination limit must fail")
    } catch { precondition(error.localizedDescription.contains("pagination")) }
    let complete: [Int] = try await api.pages { page in GitHubPage(items: [page], total: 2) }
    precondition(complete == [1, 2])
}

@MainActor func nativeRendererInvalidatesReplacedSource() {
    let owner = VirtualDiffView.Coordinator()
    let first = ChangedFile(id: "same.ex", lines: [.init(id: 1, old: nil, new: 1, text: "before", kind: .added)])
    owner.update(VirtualDiffView(file: first, unified: true, annotations: [:], outside: nil, fileRevision: "same-head", revision: "", comment: { _ in }))
    let second = ChangedFile(id: "same.ex", lines: [.init(id: 1, old: nil, new: 1, text: "after", kind: .added)])
    owner.update(VirtualDiffView(file: second, unified: true, annotations: [:], outside: nil, fileRevision: "same-head", revision: "", comment: { _ in }))
    precondition(owner.right[1]?.string == "after")
    precondition(owner.rows.count == 1)
}

@MainActor func repositoryBranchCacheRetainsAndRefreshes() async throws {
    ManagementStub.reset()
    let api = managementClient(); defer { api.session.invalidateAndCancel() }
    let cache = RepositoryBranches(), start = Date()
    await cache.refresh("owner/repo", client: api, now: start)
    precondition(cache.cached("OWNER/REPO")?.names == ["topic/feature", "topic/parent"])
    await cache.refresh("owner/repo", client: api, now: start.addingTimeInterval(299))
    precondition(ManagementStub.requests.count == 1)
    await cache.refresh("owner/repo", client: api, now: start.addingTimeInterval(301))
    precondition(ManagementStub.requests.count == 2)
    let model = PRManagement(); model.branchDirectory = cache
    let pr = PullRequest(number: 10, repository: "owner/repo", title: "Test", author: "author", requested: false, files: [], head: "head")
    model.reset(pr.id)
    await model.findBranches("", pr: pr, client: api)
    model.reset("owner/repo#11")
    await model.findBranches("", pr: pr, client: api)
    precondition(ManagementStub.requests.count == 2 && model.branches.count == 2)
    await cache.refresh("owner/repo", client: api, force: true)
    precondition(ManagementStub.requests.count == 3)
    cache.entry("another/repo").names = ["different"]
    precondition(cache.cached("owner/repo")?.names.count == 2)
    cache.clear()
    precondition(cache.cached("owner/repo") == nil && cache.cached("another/repo") == nil)
    await cache.refresh("owner/repo", client: api)
    precondition(ManagementStub.requests.count == 4)
    let store = ReviewStore(client: api, automaticallyPreloadDirectory: false)
    store.repositoryBranches.entry("owner/repo").names = ["private"]
    store.resetConnectionState()
    precondition(store.repositoryBranches.cached("owner/repo") == nil)
}

@MainActor func repositoryRefreshCoordinatesCadenceAndScopes() async {
    let coordinator = RepositoryRefreshCoordinator(), start = Date()
    var hourly: [Bool] = [], branches: [Bool] = []
    let jobs: [RepositoryRefreshCoordinator.Job] = [
        .init(name: "directory") { forced in hourly.append(forced); try? await Task.sleep(for: .milliseconds(20)) },
        .init(name: "branches", interval: 300) { forced in branches.append(forced) }
    ]
    coordinator.configure(scope: "account|repo", jobs: jobs)
    async let first: Void = coordinator.refreshDue(now: start)
    async let second: Void = coordinator.refreshDue(now: start)
    _ = await (first, second)
    precondition(hourly == [false] && branches == [false])
    coordinator.configure(scope: "account|repo", jobs: jobs)
    await coordinator.refreshDue(now: start.addingTimeInterval(299))
    precondition(hourly.count == 1 && branches.count == 1)
    await coordinator.refreshDue(now: start.addingTimeInterval(301))
    precondition(hourly.count == 1 && branches == [false, true])
    await coordinator.refreshDue(now: start.addingTimeInterval(7200))
    precondition(hourly == [false, true] && branches.count == 3)
    await coordinator.refreshDue(now: start.addingTimeInterval(7201), force: true)
    precondition(hourly.count == 3 && branches.count == 4)
    coordinator.configure(scope: "new-account|repo", jobs: jobs)
    await coordinator.refreshDue(now: start.addingTimeInterval(7202))
    precondition(hourly.last == false && hourly.count == 4)
    coordinator.clear()
    await coordinator.refreshDue(now: start.addingTimeInterval(20000), force: true)
    precondition(hourly.count == 4 && branches.count == 5)
}

@MainActor func viewHistoryPreservesBackForwardAndBranches() {
    var swipe = HistorySwipe()
    swipe.begin(allowed: true); swipe.add(x: 120, y: 4)
    precondition(swipe.end() == 1 && swipe.end() == nil)
    swipe.begin(allowed: true); swipe.add(x: -120, y: 4)
    precondition(swipe.end() == -1)
    swipe.begin(allowed: true); swipe.add(x: 30, y: 0)
    precondition(swipe.end() == nil)
    swipe.begin(allowed: true); swipe.add(x: 120, y: 90)
    precondition(swipe.end() == nil)
    swipe.begin(allowed: false); swipe.add(x: 120, y: 0)
    precondition(swipe.end() == nil)
    swipe.begin(allowed: true); swipe.add(x: 120, y: 0)
    precondition(swipe.end(cancelled: true) == nil)
    let history = ViewHistory<Int>()
    history.record(1); history.record(1); history.record(2); history.record(3)
    precondition(history.entries == [1, 2, 3] && history.destination(1) == nil)
    history.move(-1); precondition(history.current == 2 && history.destination(1) == 3)
    history.record(2); precondition(history.entries.count == 3)
    history.move(1); precondition(history.current == 3)
    history.move(-1); history.record(4)
    precondition(history.entries == [1, 2, 4] && history.destination(1) == nil)
    for n in 5...110 { history.record(n) }
    precondition(history.entries.count == 100 && history.current == 110)
    history.clear(); precondition(history.current == nil && history.destination(-1) == nil)
    let visit = WorkspaceVisit(location: .myPRDetail, repository: "owner/repo", prID: "owner/repo#10", tab: "CI", author: "colleague")
    let visits = ViewHistory<WorkspaceVisit>(); visits.record(visit)
    precondition(visits.current == visit)
}

@MainActor func backgroundSyntaxMatchesSynchronousRendering() async {
    let patch = "@@ -1,2 +1,2 @@\n def sample do\n-  1\n+  2"
    let file = ChangedFile(id: "sample.ex", lines: PatchParser.parse(patch), oldSource: "def sample do\n  1", newSource: "def sample do\n  2")
    for side in ["LEFT", "RIGHT"] {
        CodeGem.clearCache()
        let expected = CodeGem.highlighted(file, side: side)
        CodeGem.clearCache()
        await CodeGem.warm(file, side: side)
        precondition(CodeGem.highlighted(file, side: side) == expected)
    }
    CodeGem.clearCache()
}

func fileFiltersCombinePathsAndExtensions() {
    let paths = ["lib/a.ex", "test/a_test.exs", "README.md", "Makefile", "assets/ICON.PNG"]
    precondition(FileTreeFilter.paths(paths, query: " A_ ", excludedExtensions: []) == ["test/a_test.exs"])
    precondition(FileTreeFilter.paths(paths, query: "", excludedExtensions: ["ex", "exs"]) == ["README.md", "Makefile", "assets/ICON.PNG"])
    precondition(FileTreeFilter.paths(paths, query: "assets", excludedExtensions: ["png"]).isEmpty)
    precondition(FileTreeFilter.paths(paths, query: "", excludedExtensions: [""]).count == 4)
    precondition(FileTreeFilter.paths(paths, query: "", excludedExtensions: []) == paths)
    let filtered = FileTreeFilter.paths(paths, query: "a_test", excludedExtensions: [])
    precondition(FileTreeEntry.rows(paths: filtered, collapsed: []).map(\.id) == ["test", "test/a_test.exs"])
}

func headerReviewDecisionOnlyShowsDecisions() {
    precondition(PRReviewDecision.label("APPROVED") == "Approved")
    precondition(PRReviewDecision.label("CHANGES_REQUESTED") == "Changes requested")
    precondition(PRReviewDecision.label("REVIEW_REQUIRED") == nil)
    precondition(PRReviewDecision.label(nil) == nil)
}
