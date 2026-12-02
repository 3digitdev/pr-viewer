import Foundation

final class PostedCommentStub: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var mode = "ok"
    nonisolated(unsafe) private static var mutations = 0
    static func reset(_ value: String) { lock.withLock { mode = value; mutations = 0 } }
    static var count: Int { lock.withLock { mutations } }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let mode = Self.lock.withLock { Self.mode }
        var bytes = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open(); defer { stream.close() }
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let n = stream.read(&buffer, maxLength: buffer.count)
                if n <= 0 { break }; bytes.append(contentsOf: buffer.prefix(n))
            }
        }
        let input = (try? JSONSerialization.jsonObject(with: bytes)) as? [String: Any] ?? [:]
        let query = input["query"] as? String ?? ""
        let vars = input["variables"] as? [String: Any] ?? [:]
        let payload: [String: Any]
        if request.url!.path == "/user" { payload = ["login": mode == "account" ? "other" : "tester"] }
        else if query.contains("mutation") {
            Self.lock.withLock { Self.mutations += 1 }
            if query.contains("updatePullRequestReviewComment") {
                payload = ["data": ["updatePullRequestReviewComment": ["pullRequestReviewComment": mode == "unconfirmed" ? NSNull() as Any : ["id": "comment", "body": vars["body"] as! String] as Any]]]
            } else {
                payload = ["data": ["deletePullRequestReviewComment": ["clientMutationId": mode == "unconfirmed" ? "wrong" : vars["receipt"] as! String]]]
            }
        } else if query.contains("... on PullRequestReviewComment") {
            payload = ["data": ["node": ["id": "comment", "viewerDidAuthor": mode != "foreign", "viewerCanUpdate": mode != "denied", "viewerCanDelete": mode != "denied", "pullRequest": ["number": mode == "wrongPR" ? 2 : 1, "repository": ["nameWithOwner": "owner/repo"]]]]]
        } else {
            payload = ["data": ["repository": ["pullRequest": ["reviewThreads": ["nodes": [], "pageInfo": ["hasNextPage": false, "endCursor": NSNull()]]]]]]
        }
        let data = try! JSONSerialization.data(withJSONObject: payload)
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data); client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
@MainActor func postedCommentMutationsRespectOwnershipAndConfirmation() async throws {
    let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [PostedCommentStub.self]
    let api = GitHubClient(token: "test", session: URLSession(configuration: config))
    defer { api.session.invalidateAndCancel() }
    let store = ReviewStore(client: api, automaticallyPreloadDirectory: false)
    store.demo = false; store.login = "tester"
    let pr = PullRequest(number: 1, repository: "owner/repo", title: "Test", author: "author", requested: false, files: [])
    let comment = ThreadComment(id: "comment", author: APIUser(login: "tester"), body: "Original", createdAt: "", url: "", diffHunk: "", viewerCanUpdate: true, viewerCanDelete: true, viewerDidAuthor: true)
    for body in ["Edited", nil] as [String?] {
        PostedCommentStub.reset("ok")
        try await store.changePostedComment(comment, pr: pr, body: body)
        precondition(PostedCommentStub.count == 1 && !store.posting)
        for mode in ["foreign", "denied", "wrongPR", "account", "unconfirmed"] {
            PostedCommentStub.reset(mode)
            do { try await store.changePostedComment(comment, pr: pr, body: body); preconditionFailure("Must reject \(mode)") } catch {}
            precondition(!store.posting)
            precondition(PostedCommentStub.count == (mode == "unconfirmed" ? 1 : 0))
        }
    }
    PostedCommentStub.reset("ok")
    do { try await store.changePostedComment(comment, pr: pr, body: "  "); preconditionFailure("Empty edits must fail") } catch {}
    precondition(PostedCommentStub.count == 0)
}
