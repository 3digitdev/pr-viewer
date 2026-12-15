import Foundation

@MainActor final class StackPRPreloader {
    typealias Loader = @MainActor (PullRequest) async throws -> PullRequest
    private struct Entry { let pr: PullRequest; let date: Date; let referenceHead: String }
    private struct Request { let token: UUID; let task: Task<PullRequest, Error> }
    private var entries: [String: Entry] = [:]
    private var requests: [String: Request] = [:]
    private var order: [PullRequest] = []
    private var loader: Loader?
    private(set) var currentID: String?
    private(set) var allowed = Set<String>()
    private(set) var snapshot: StackSnapshot?
    let lifetime: TimeInterval
    let byteLimit: Int
    init(lifetime: TimeInterval = 300, byteLimit: Int = 64_000_000) { self.lifetime = lifetime; self.byteLimit = byteLimit }
    var cachedIDs: Set<String> { Set(entries.keys) }
    var pendingIDs: Set<String> { Set(requests.keys) }
    var files: [ChangedFile] { entries.values.flatMap { $0.pr.files } }
    func reference(_ id: String) -> PullRequest? { order.first { $0.id == id } }
    func cached(_ reference: PullRequest) -> PullRequest? {
        guard let entry = entries[reference.id], Date().timeIntervalSince(entry.date) < lifetime,
              reference.head.isEmpty || reference.head == "demo" || reference.head == entry.pr.head || reference.head == entry.referenceHead else { return nil }
        return entry.pr
    }
    func pending(_ id: String) -> Task<PullRequest, Error>? { requests[id]?.task }
    func updateReview(_ pr: PullRequest, decision: String?) {
        guard order.contains(where: { $0.id == pr.id }) else { return }
        snapshot = snapshot?.updatingReview(number: pr.number, decision: decision)
    }
    func clear() {
        for request in requests.values { request.task.cancel() }
        for entry in entries.values { CodeGem.discardCache(for: entry.pr.files) }
        requests.removeAll(); entries.removeAll(); order = []; allowed = []; currentID = nil; snapshot = nil; loader = nil
    }
    func configure(current: PullRequest, snapshot: StackSnapshot, loaded: Bool, loader: @escaping Loader) {
        guard snapshot.members.count > 1 else { clear(); return }
        self.snapshot = snapshot
        order = snapshot.members.map { $0.pull(repository: current.repository) }
        self.loader = loader
        retarget(current.id)
        if loaded, currentID == current.id { entries[current.id] = Entry(pr: current, date: Date(), referenceHead: reference(current.id)?.head ?? current.head); trim() }
    }
    func retarget(_ id: String?) {
        guard let id, let index = order.firstIndex(where: { $0.id == id }), let snapshot,
              Date().timeIntervalSince(snapshot.loadedAt) < lifetime else { clear(); return }
        currentID = id
        let neighbors = Array(order[max(0, index - 1)...min(order.count - 1, index + 1)])
        allowed = Set(neighbors.map(\.id))
        for key in Array(requests.keys) where !allowed.contains(key) { requests.removeValue(forKey: key)?.task.cancel() }
        for key in Array(entries.keys) where !allowed.contains(key) || Date().timeIntervalSince(entries[key]!.date) >= lifetime {
            if let removed = entries.removeValue(forKey: key) { CodeGem.discardCache(for: removed.pr.files) }
        }
        trim()
        guard let loader else { return }
        for reference in neighbors where reference.id != id && cached(reference) == nil && requests[reference.id] == nil {
            let token = UUID()
            let task = Task<PullRequest, Error>(priority: .utility) { [weak self] in
                do {
                    let loaded = try await loader(reference)
                    guard let self, !Task.isCancelled, self.allowed.contains(reference.id), self.requests[reference.id]?.token == token else { CodeGem.discardCache(for: loaded.files); throw CancellationError() }
                    self.entries[reference.id] = Entry(pr: loaded, date: Date(), referenceHead: reference.head)
                    self.requests.removeValue(forKey: reference.id)
                    self.trim()
                    Diagnostics.shared.record("PERF stack preload \(reference.id) ready", level: "PERF")
                    return loaded
                } catch {
                    if self?.requests[reference.id]?.token == token { self?.requests.removeValue(forKey: reference.id) }
                    throw error
                }
            }
            requests[reference.id] = Request(token: token, task: task)
        }
    }
    private func trim() {
        func bytes(_ pr: PullRequest) -> Int {
            pr.files.reduce(0) { sum, file in sum + (file.oldSource?.utf8.count ?? 0) + (file.newSource?.utf8.count ?? 0) + file.lines.reduce(0) { $0 + $1.text.utf8.count } }
        }
        var used = currentID.flatMap { entries[$0] }.map { bytes($0.pr) } ?? 0
        for id in entries.keys.sorted() where id != currentID {
            let size = bytes(entries[id]!.pr)
            if used + size > byteLimit { if let removed = entries.removeValue(forKey: id) { CodeGem.discardCache(for: removed.pr.files) } } else { used += size }
        }
    }
}
extension ReviewStore {
    func preloadStack(_ pr: PullRequest, snapshot: StackSnapshot, loaded: Bool = false) {
        guard !demo, activeDetailID == pr.id else { return }
        stackPreloader.configure(current: pr, snapshot: snapshot, loaded: loaded) { [weak self] reference in
            guard let self else { throw CancellationError() }
            return try await self.load(reference, background: true)
        }
    }
    func restorePreloadedStack(_ reference: PullRequest) {
        guard let snapshot = stackPreloader.snapshot, stackPreloader.allowed.contains(reference.id) else { return }
        for member in snapshot.members { stackCache[stackKey(member.pull(repository: reference.repository))] = snapshot }
    }
}
