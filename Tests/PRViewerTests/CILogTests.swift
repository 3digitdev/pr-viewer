import Foundation

final class CILogStub: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var count = 0
    nonisolated(unsafe) private static var expired = false
    static func reset(expired: Bool = false) { lock.withLock { count = 0; self.expired = expired } }
    static var requests: Int { lock.withLock { count } }
    private let stateLock = NSLock()
    private var stopped = false
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let expired = Self.lock.withLock { Self.count += 1; return Self.expired }
        precondition(request.httpMethod == "GET" && request.url!.path.hasSuffix("/jobs/13/logs"))
        let response = HTTPURLResponse(url: request.url!, statusCode: expired ? 410 : 200, httpVersion: nil, headerFields: nil)!
        let log = "2026-12-01T18:11:39.0000000Z ##[group]mix test\n2026-12-01T18:11:40.0000000Z \u{001B}[31mExpected true, got false\u{001B}[0m\n2026-12-01T18:11:41.0000000Z ##[endgroup]\n2026-12-01T18:11:42.0000000Z ##[error]Process completed with exit code 1."
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.05) { [self] in
            guard !stateLock.withLock({ stopped }) else { return }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(log.utf8)); client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() { stateLock.withLock { stopped = true } }
}
@MainActor func ciLogsPreserveOutputGroupingAndCacheLifetime() async throws {
    let document = CILogDocument("\u{FEFF}2026-12-01T18:11:39.123Z ##[group]mix test\n2026-12-01T18:11:40.123Z \u{001B}[31mExpected true\u{001B}[0m\n2026-12-01T18:11:41.123Z ##[endgroup]\n2026-12-01T18:11:42.123Z ##[error]exit code 1")
    precondition(document.lines.count == 4 && document.lines[1].text == "Expected true")
    precondition(document.lines[3].isError && document.lines[3].id == 4)
    precondition(CILogDocument.visible(document.lines, expanded: [], search: "").map(\.line.id) == [1, 4])
    precondition(CILogDocument.visible(document.lines, expanded: [1], search: "").map(\.line.id) == [1, 2, 4])
    precondition(CILogDocument.visible(document.lines, expanded: [], search: "Expected").map(\.line.id) == [2])
    let step = ManagedJob.Step(number: 3, name: "Tests", status: "completed", conclusion: "failure", started_at: "2026-12-01T18:11:39Z", completed_at: "2026-12-01T18:11:42Z")
    precondition(document.output(for: step).count == 4)
    precondition(CIJobLogs.jobID("https://github.com/owner/repo/actions/runs/12/job/13?pr=10", repository: "owner/repo") == 13)
    precondition(CIJobLogs.jobID("https://github.com/other/repo/actions/runs/12/job/13", repository: "owner/repo") == nil)
    precondition(CIJobLogs.jobID("https://evil.test/owner/repo/actions/runs/12/job/13", repository: "owner/repo") == nil)
    CILogStub.reset()
    let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [CILogStub.self]
    let api = GitHubClient(token: "test-only-token", session: URLSession(configuration: config))
    defer { api.session.invalidateAndCancel() }
    let cache = CIJobLogs()
    async let first: Void = cache.load(13, repository: "owner/repo", client: api)
    async let second: Void = cache.load(13, repository: "owner/repo", client: api)
    _ = await (first, second)
    precondition(CILogStub.requests == 1 && cache.entry(13).document?.lines.count == 4 && !cache.entry(13).loading)
    await cache.load(13, repository: "owner/repo", client: api)
    precondition(CILogStub.requests == 1)
    cache.clear(); precondition(cache.entry(13).document == nil)
    CILogStub.reset(expired: true)
    await cache.load(13, repository: "owner/repo", client: api)
    precondition(cache.entry(13).document == nil && cache.entry(13).logError.contains("expired") && !cache.entry(13).loading)
    cache.clear(); CILogStub.reset()
    let stale = Task { await cache.load(13, repository: "owner/repo", client: api) }
    try await Task.sleep(for: .milliseconds(10)); cache.clear(); await stale.value
    precondition(cache.entry(13).document == nil && !cache.entry(13).loading)
    let store = ReviewStore(client: api, automaticallyPreloadDirectory: false)
    store.jobLogs.entry(13).document = document
    store.transitionDetail(to: "owner/repo#10")
    precondition(store.jobLogs.entry(13).document == nil)
}
