import Foundation

// One scheduler for repository metadata. New cache domains register here rather
// than adding timers to views. It runs only while PR Viewer is open.
@MainActor final class RepositoryRefreshCoordinator {
    struct Job {
        let name: String
        var interval: TimeInterval = 3600
        let refresh: @MainActor (Bool) async -> Void
    }
    private var scope = ""
    private var jobs: [String: Job] = [:]
    private var attempted: [String: Date] = [:]
    private var running: [String: Task<Void, Never>] = [:]
    private var generation = UUID()
    func configure(scope: String, jobs: [Job]) {
        guard self.scope != scope else { return }
        clear(); self.scope = scope
        self.jobs = Dictionary(uniqueKeysWithValues: jobs.map { ($0.name, $0) })
    }
    func clear() {
        generation = UUID()
        for task in running.values { task.cancel() }
        running = [:]; attempted = [:]; jobs = [:]; scope = ""
    }
    func refreshDue(now: Date = Date(), force: Bool = false) async {
        let token = generation
        var pending: [Task<Void, Never>] = []
        for (name, job) in jobs {
            if let task = running[name] { pending.append(task); continue }
            if !force, let date = attempted[name], now.timeIntervalSince(date) < job.interval { continue }
            let reload = force || attempted[name] != nil
            attempted[name] = now
            let task = Task { [weak self] in
                guard !Task.isCancelled else { return }
                await job.refresh(reload)
                guard let self, self.generation == token else { return }
                self.running[name] = nil
            }
            running[name] = task; pending.append(task)
        }
        for task in pending { await task.value }
    }
}

extension ReviewStore {
    func configureRepositoryRefresh(_ repository: String) {
        guard !demo, automaticallyPreloadDirectory, !repository.isEmpty else { return }
        repositoryRefresh.configure(scope: "\(connectionID)|\(repository.lowercased())", jobs: [
            .init(name: "branches", interval: RepositoryBranches.freshness) { [weak self] force in
                guard let self else { return }
                await repositoryBranches.refresh(repository, client: client, force: force)
            },
            .init(name: "pull-request directory") { [weak self] force in
                await self?.preloadPRs(repository, force: force)
            },
            .init(name: "people and teams") { [weak self] force in
                await self?.preloadDirectory(repository, force: force)
            },
            .init(name: "stack directory") { [weak self] force in
                await self?.preloadStackPositions(repository: repository, force: force)
            }
        ])
    }
    func warmRepositoryCaches(_ repository: String) {
        configureRepositoryRefresh(repository)
        Task { await repositoryRefresh.refreshDue() }
    }
}
