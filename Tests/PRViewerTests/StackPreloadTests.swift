import Foundation

@MainActor private final class StackLoadGate {
    var calls: [Int] = []
    var waits: [Int: CheckedContinuation<PullRequest, Error>] = [:]
    func load(_ pr: PullRequest) async throws -> PullRequest {
        calls.append(pr.number)
        return try await withCheckedThrowingContinuation { waits[pr.number] = $0 }
    }
    func finish(_ pr: PullRequest) { waits.removeValue(forKey: pr.number)?.resume(returning: pr) }
    func finishAll() { for key in Array(waits.keys) { waits.removeValue(forKey: key)?.resume(throwing: CancellationError()) } }
}
@MainActor func stackPreloadingRollsWithoutBlockingAndRejectsLateResults() async throws {
    func pr(_ number: Int, text: String = "code") -> PullRequest {
        PullRequest(number: number, repository: "preload/repo", title: "PR \(number)", author: "author", requested: false,
                    files: [ChangedFile(id: "file\(number).swift", lines: [], newSource: text)], head: "head\(number)")
    }
    let members = try (1...5).map { number in
        try JSONDecoder().decode(StackPR.self, from: JSONSerialization.data(withJSONObject: [
            "number": number, "title": "PR \(number)", "state": "OPEN", "isDraft": false, "headRefOid": "head\(number)",
            "comments": ["totalCount": 0], "reviewThreads": ["totalCount": 0, "nodes": []], "commits": ["nodes": []]
        ]))
    }
    let snapshot = StackSnapshot(members: members, source: "Test stack", loadedAt: Date())
    let cache = StackPRPreloader(), gate = StackLoadGate()
    func settle() async { for _ in 0..<20 { await Task.yield() } }
    cache.configure(current: pr(3), snapshot: snapshot, loaded: true, loader: gate.load)
    precondition(cache.cachedIDs == [pr(3).id])
    precondition(cache.pendingIDs == [pr(2).id, pr(4).id])
    // configure returns before either network operation can finish.
    await settle()
    precondition(Set(gate.calls) == [2, 4])
    let promoted = cache.pending(pr(4).id)!
    gate.finish(pr(4)); _ = try await promoted.value
    precondition(cache.cached(pr(4))?.files.count == 1)
    cache.retarget(pr(4).id)
    await settle()
    precondition(cache.allowed == [pr(3).id, pr(4).id, pr(5).id])
    precondition(cache.pendingIDs == [pr(5).id])
    gate.finish(pr(2)) // This canceled response deliberately arrives late.
    let five = cache.pending(pr(5).id)!
    gate.finish(pr(5)); _ = try await five.value
    precondition(!cache.cachedIDs.contains(pr(2).id))
    precondition(cache.cachedIDs == [pr(3).id, pr(4).id, pr(5).id])
    cache.retarget(pr(5).id)
    precondition(cache.allowed == [pr(4).id, pr(5).id])
    precondition(cache.cachedIDs == [pr(4).id, pr(5).id])
    cache.retarget("another/repo#1")
    precondition(cache.cachedIDs.isEmpty && cache.pendingIDs.isEmpty && cache.snapshot == nil)

    let small = StackPRPreloader(byteLimit: 10), smallGate = StackLoadGate()
    small.configure(current: pr(3), snapshot: snapshot, loaded: true, loader: smallGate.load)
    await settle()
    let large = small.pending(pr(4).id)!
    smallGate.finish(pr(4, text: String(repeating: "x", count: 100)))
    _ = try await large.value
    precondition(small.cachedIDs == [pr(3).id])
    small.clear(); smallGate.finishAll(); await settle()
    precondition(small.cachedIDs.isEmpty && small.pendingIDs.isEmpty)

    let expired = StackPRPreloader(lifetime: 0)
    expired.configure(current: pr(3), snapshot: snapshot, loaded: true, loader: gate.load)
    precondition(expired.cached(pr(3)) == nil && expired.cachedIDs.isEmpty)
    gate.finishAll()

    // Integration: promote a pending preload without a second fetch or stuck loading flag.
    let originalScope = PRLinkScope.preferences.object(forKey: "repositories")
    defer { PRLinkScope.preferences.set(originalScope, forKey: "repositories") }
    let store = ReviewStore(automaticallyPreloadDirectory: false), integration = StackLoadGate()
    store.demo = false; store.login = "stack-preload-test"; store.activeDetailID = pr(3).id
    store.stackPreloader.configure(current: pr(3), snapshot: snapshot, loaded: true, loader: integration.load)
    await settle()
    precondition(store.prepareToOpen(pr(4)))
    let selecting = Task { await store.select(pr(4).id) }
    await settle()
    integration.finish(pr(4))
    await selecting.value
    precondition(store.openedPR?.id == pr(4).id && store.openedPR?.files.count == 1)
    precondition(store.loadingPRs[pr(4).id] == nil)
    precondition(store.stack(pr(4))?.members.count == 5)
    precondition(integration.calls.filter { $0 == 4 }.count == 1)
    // A posted review updates every member's view of the stack, including the
    // saved snapshot restored when navigating to the next PR.
    store.setReviewDecision("APPROVED", for: pr(4))
    precondition(store.reviewDecisions[store.stackKey(pr(4))] == "APPROVED")
    for number in 1...5 {
        precondition(store.stack(pr(number))?.members.first { $0.number == 4 }?.reviewLabel == "Approved")
    }
    store.restorePreloadedStack(pr(5))
    precondition(store.stack(pr(5))?.members.first { $0.number == 4 }?.reviewLabel == "Approved")
    store.setReviewDecision("CHANGES_REQUESTED", for: pr(4))
    precondition(store.stack(pr(4))?.members.first { $0.number == 4 }?.reviewLabel == "Changes requested")
    store.setReviewDecision(nil, for: pr(4))
    precondition(store.stack(pr(4))?.members.first { $0.number == 4 }?.reviewLabel == "Not reviewed")
    precondition(store.reviewDecisions[store.stackKey(pr(4))] == nil)
    precondition(store.stackPreloader.snapshot?.loadedAt == snapshot.loadedAt)
    store.resetConnectionState()
    integration.finishAll(); await settle()
    precondition(store.stackPreloader.cachedIDs.isEmpty && store.stackPreloader.pendingIDs.isEmpty)
}
