import Foundation
import Observation

// Repository metadata survives PR/detail switches, but never an account change.
@MainActor @Observable final class RepositoryBranches {
    @MainActor @Observable final class Entry {
        var names: [String] = []
        var loading = false
        var error = ""
        var updatedAt: Date?
        var attemptedAt: Date?
        @ObservationIgnored var task: Task<Void, Never>?
    }
    private var entries: [String: Entry] = [:]
    private var generation = UUID()
    static let freshness: TimeInterval = 5 * 60
    func entry(_ repository: String) -> Entry {
        let key = repository.lowercased()
        if let existing = entries[key] { return existing }
        let result = Entry(); entries[key] = result; return result
    }
    func cached(_ repository: String) -> Entry? { entries[repository.lowercased()] }
    func clear() {
        generation = UUID()
        for value in entries.values { value.task?.cancel(); value.task = nil; value.loading = false }
        entries = [:]
    }
    func refresh(_ repository: String, client: GitHubClient, force: Bool = false, now: Date = Date()) async {
        guard !repository.isEmpty else { return }
        let value = entry(repository)
        if let task = value.task { await task.value; return }
        if !force {
            if let date = value.updatedAt, now.timeIntervalSince(date) < Self.freshness { return }
            if let date = value.attemptedAt, now.timeIntervalSince(date) < 60 { return }
        }
        let token = generation
        value.loading = true; value.error = ""; value.attemptedAt = now
        let task = Task { [weak self] in
            guard let self else { return }
            defer { if generation == token { value.loading = false; value.task = nil } }
            do {
                struct Branch: Decodable, Sendable { let name: String }
                var names: Set<String> = []
                for page in 1...100 {
                    let batch: [Branch] = try await client.request("/repos/\(repository)/branches?per_page=100&page=\(page)")
                    guard generation == token, !Task.isCancelled else { return }
                    names.formUnion(batch.map(\.name))
                    let sorted = names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
                    // Preserve the complete old snapshot during a refresh.
                    if value.updatedAt == nil { value.names = sorted }
                    if batch.count < 100 { value.names = sorted; value.updatedAt = now; return }
                }
                throw GitHubFailure(message: "Branch loading reached the supported pagination limit. Some branches may be unavailable.")
            } catch is CancellationError {} catch {
                if generation == token, !Task.isCancelled { value.error = error.localizedDescription }
            }
        }
        value.task = task
        await task.value
    }
}
