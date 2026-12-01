import SwiftUI

struct DiffLine: Identifiable, Hashable, Sendable {
    let id: Int
    let old: Int?
    let new: Int?
    let text: String
    let kind: Kind
    enum Kind: Sendable { case context, added, removed, header }
}
struct ChangedFile: Identifiable, Hashable, Sendable {
    let id: String
    let lines: [DiffLine]
    var oldSource: String? = nil
    var newSource: String? = nil
    var additions: Int? = nil
    var deletions: Int? = nil
    var addedLines: Int { additions ?? lines.filter { $0.kind == .added }.count }
    var removedLines: Int { deletions ?? lines.filter { $0.kind == .removed }.count }
}
struct PullRequest: Identifiable, Hashable, Sendable {
    var id: String { "\(repository)#\(number)" }
    let number: Int
    let repository: String
    let title: String
    let author: String
    let requested: Bool
    var files: [ChangedFile]
    var head: String = "demo"
    var base: String = "main"
    var state: String = "open"
    var descriptionText: String? = nil
    var additions: Int? = nil
    var deletions: Int? = nil
    var createdAt: String? = nil
    var closedAt: String? = nil
}
struct ReviewComment: Identifiable, Codable {
    var id = UUID()
    let pr: String
    let account: String
    let commit: String
    let file: String
    let line: Int
    var startLine: Int? = nil
    let side: String
    let body: String
    var posted: Bool
}
let fixtures: [PullRequest] = [
    PullRequest(number: 142, repository: "acme/orbit", title: "Cache repository responses", author: "maya", requested: true, files: [
        ChangedFile(id: "Sources/RepositoryStore.swift", lines: [
            .init(id: 1, old: 18, new: 18, text: "func repositories() async throws -> [Repository] {", kind: .context),
            .init(id: 2, old: 19, new: nil, text: "    return try await client.fetchRepositories()", kind: .removed),
            .init(id: 3, old: nil, new: 19, text: "    if let cached = cache.repositories {", kind: .added),
            .init(id: 4, old: nil, new: 20, text: "        return cached", kind: .added),
            .init(id: 5, old: nil, new: 21, text: "    }", kind: .added),
            .init(id: 6, old: nil, new: 22, text: "    let result = try await client.fetchRepositories()", kind: .added),
            .init(id: 7, old: nil, new: 23, text: "    cache.repositories = result", kind: .added),
            .init(id: 8, old: nil, new: 24, text: "    return result", kind: .added),
            .init(id: 9, old: 20, new: 25, text: "}", kind: .context)
        ]),
        ChangedFile(id: "Tests/RepositoryStoreTests.swift", lines: [
            .init(id: 1, old: nil, new: 1, text: "@Test func reusesCachedRepositories() async throws {", kind: .added),
            .init(id: 2, old: nil, new: 2, text: "    let store = RepositoryStore(client: stub)", kind: .added),
            .init(id: 3, old: nil, new: 3, text: "    _ = try await store.repositories()", kind: .added),
            .init(id: 4, old: nil, new: 4, text: "    _ = try await store.repositories()", kind: .added),
            .init(id: 5, old: nil, new: 5, text: "    #expect(stub.requestCount == 1)", kind: .added),
            .init(id: 6, old: nil, new: 6, text: "}", kind: .added)
        ])]),
    PullRequest(number: 87, repository: "acme/compass", title: "Clarify empty state copy", author: "leo", requested: false, files: [
        ChangedFile(id: "Sources/EmptyState.swift", lines: [
            .init(id: 1, old: 12, new: nil, text: "Text(\"Nothing here\")", kind: .removed),
            .init(id: 2, old: nil, new: 12, text: "Text(\"You're all caught up\")", kind: .added)
        ])])
]

@MainActor @Observable final class ReviewStore {
    var comments: [ReviewComment] = [] { didSet { save() } }
    var activity = "" { didSet { if !activity.isEmpty && !activity.hasPrefix("Showing ") { Diagnostics.shared.record(activity, level: "INFO") } } }
    var error: String? { didSet { if let error { Diagnostics.shared.record(error) } } }
    var login = ""
    var demo = true
    var busy = false
    var posting = false
    var resolvingThread: String?
    var replyEditorCount = 0
    var threads: [String: [ReviewThread]] = [:]
    var commentNavigation: CommentNavigation?
    @ObservationIgnored private var inlineAnchors: [String: Int] = [:]
    func threadAnchor(_ thread: ReviewThread, file: ChangedFile, pr: PullRequest) -> Int? {
        let key = "\(pr.id)|\(pr.head)|\(file.id)|\(file.lines.count)|\(thread.id)|\(thread.line ?? -1)|\(thread.isOutdated)"
        if let result = inlineAnchors[key] { return result < 0 ? nil : result }
        let result = InlineThreadLayout.anchor(thread, in: file)
        if inlineAnchors.count > 4096 { inlineAnchors.removeAll() }
        inlineAnchors[key] = result ?? -1
        return result
    }
    @ObservationIgnored private var preparedPRFiles: [String: [ChangedFile]] = [:]
    var loadingPRs: [String: UUID] = [:]
    var detailEpoch = UUID()
    var activeDetailID: String?
    var localReviewVersion = 0
    private var recentPRs: [String: (pr: PullRequest, loadedAt: Date)] = [:]
    private var threadsLoadedAt: [String: Date] = [:]
    var myReviews: [String: String] = [:]
    var myReviewDates: [String: Date] = [:]
    var stackCommentCache: [String: (comments: [StackIssueComment], loadedAt: Date)] = [:]
    private func recentPR(_ reference: PullRequest) -> PullRequest? {
        guard let cached = recentPRs[account + "|" + reference.id], Date().timeIntervalSince(cached.loadedAt) < 60 else { return nil }
        return cached.pr
    }
    var threadExpansion: [String: Bool] = [:]
    var loadingThreads = Set<String>()
    var threadErrors: [String: String] = [:]
    var pulls = fixtures
    var openedPR: PullRequest?
    var page = 1
    var totalResults = 0
    var hasSearchResults = false
    var activeSearchText = ""
    var filters = PRFilters()
    var activeFilterSetID: String?
    var stackPositions: [String: StackPosition] = [:]
    var stackDirectoryScopes: Set<String> = []
    var stackCache: [String: StackSnapshot] = [:]
    var loadingStacks: Set<String> = []
    var stackErrors: [String: String] = [:]
    var ciCache: [String: CISnapshot] = [:]
    var ciRequests: [String: Task<CISnapshot, Never>] = [:]
    var activeFilters = PRFilters()
    var estimatedTotal = false
    var quickPRs: [CachedPR] = []
    var quickPRLoading = false
    var quickPRVersion = 0
    var quickPRError: String?
    private var quickPRScope = ""
    func preloadPRs(_ repository: String, force: Bool = false) async {
        guard !demo else { return }
        let scope = account.lowercased() + ":" + repository.lowercased()
        guard force || quickPRScope != scope else { return }
        quickPRScope = scope; quickPRLoading = true; quickPRError = nil
        let key = "quickPRs.v1." + scope
        quickPRs = (UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([CachedPR].self, from: $0) }) ?? []
        quickPRVersion += 1
        let version = generation
        do {
            let items = try await client.openPRMetadata(repository: repository)
            guard generation == version && quickPRScope == scope else { return }
            quickPRs = items
            if let data = try? JSONEncoder().encode(quickPRs) { UserDefaults.standard.set(data, forKey: key) }
            quickPRVersion += 1
        } catch { if generation == version && quickPRScope == scope { quickPRError = error.localizedDescription } }
        if generation == version && quickPRScope == scope { quickPRLoading = false }
    }
    var directoryEntries: [ReviewerSuggestion] = [] { didSet { quickPRVersion += 1 } }
    var authorNames: [String: String] {
        directoryEntries.reduce(into: [:]) { names, entry in
            guard !entry.login.contains("/"), let name = entry.name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return }
            names[entry.login.lowercased()] = name
        }
    }
    func authorLabel(_ login: String) -> String {
        guard let name = authorNames[login.lowercased()] else { return "@" + login }
        return name + " (@" + login + ")"
    }
    var directoryLoading = false
    var directoryWarning: String?
    private var directoryScope = ""
    func preloadDirectory(_ repository: String, force: Bool = false) async {
        guard !demo else { return }
        let scope = account.lowercased() + ":" + repository.lowercased()
        if directoryScope == scope && !force { return }
        directoryScope = scope; directoryLoading = true; directoryWarning = nil
        let key = "peopleDirectory.v1." + scope
        if let data = UserDefaults.standard.data(forKey: key), let saved = try? JSONDecoder().decode(DirectorySnapshot.self, from: data) { directoryEntries = saved.people + saved.teams }
        else { directoryEntries = [] }
        let version = generation, api = client
        var people = directoryEntries.filter { !$0.login.contains("/") }, teams = directoryEntries.filter { $0.login.contains("/") }
        do { people = try await api.allPeople(repository: repository) }
        catch { if directoryScope == scope { directoryWarning = "People refresh failed: " + error.localizedDescription } }
        guard version == generation && directoryScope == scope else { return }
        directoryEntries = people + teams
        do { teams = try await api.allTeams(owner: repository.components(separatedBy: "/")[0]) }
        catch { if directoryScope == scope { directoryWarning = "Team refresh failed: " + error.localizedDescription } }
        guard version == generation && directoryScope == scope else { return }
        directoryEntries = people + teams; directoryLoading = false
        if let data = try? JSONEncoder().encode(DirectorySnapshot(people: people, teams: teams)) { UserDefaults.standard.set(data, forKey: key) }
    }
    private var filterScope = ""
    func restoreFilters(repository: String) {
        let name = localRepository?.name ?? repository
        let scope = account.lowercased() + ":" + name.lowercased()
        guard filterScope != scope else { return }
        filterScope = scope
        filters = FilterPreferences().load(account: account, repository: name)
        activeFilterSetID = FilterPreferences().activeSetID(account: account, repository: name)
        if automaticallyPreloadDirectory { Task { await preloadDirectory(name) }; Task { await preloadPRs(name) }; Task { await preloadStackPositions(repository: name) } }
    }
    func applyFilters(_ value: PRFilters, repository: String, savedSetID: String? = nil) {
        filters = value; activeFilterSetID = savedSetID
        FilterPreferences().save(value, account: account, repository: localRepository?.name ?? repository)
        FilterPreferences().saveActiveSetID(savedSetID, account: account, repository: localRepository?.name ?? repository)
    }
    func activeFilterSetName(repository: String) -> String? {
        SavedFilterPreferences().load(account: account, repository: localRepository?.name ?? repository)
            .first(where: { (activeFilterSetID == nil || $0.id == activeFilterSetID) && $0.filters.matches(filters) })?.name
    }
    private var listRequest = UUID()
    var canNextPage: Bool { page * 50 < min(totalResults, 1000) }
    var pageLabel: String {
        guard !pulls.isEmpty else { return "0 results" }
        let first = (page - 1) * 50 + 1
        return "\(first)–\(first + pulls.count - 1) of \(estimatedTotal ? "up to " : "")\(totalResults)"
    }
    var repositories: [String] = ["acme/orbit", "acme/compass"]
    var localRepository: LocalRepository?
    private let automaticallyPreloadDirectory: Bool
    private let clientOverride: GitHubClient?
    private var token = ""
    private var generation = 0
    var account: String { demo ? "demo" : login }
    var client: GitHubClient { clientOverride ?? GitHubClient(token: token, cliDirectory: localRepository?.path) }
    init(client: GitHubClient? = nil, automaticallyPreloadDirectory: Bool = true) {
        self.automaticallyPreloadDirectory = automaticallyPreloadDirectory
        clientOverride = client
        if let data = UserDefaults.standard.data(forKey: "localComments.v2"),
           let saved = try? JSONDecoder().decode([ReviewComment].self, from: data) { comments = saved }
    }
    func save() {
        if let data = try? JSONEncoder().encode(comments) { UserDefaults.standard.set(data, forKey: "localComments.v2") }
    }
    @discardableResult func transitionDetail(to next: String?, draftChoice: NSApplication.ModalResponse? = nil) -> Bool {
        guard activeDetailID != next else { return true }
        if let old = activeDetailID, hasLocalDrafts(prID: old) {
            let alert = NSAlert()
            alert.messageText = "Unfinished review drafts"
            alert.informativeText = "This PR has unfinished drafts. Preserve them for this session, or clear them? Preserved drafts clear on approval, confirmed merge, or app shutdown."
            alert.addButton(withTitle: "Preserve drafts")
            alert.addButton(withTitle: "Clear drafts")
            alert.addButton(withTitle: "Cancel")
            let answer = draftChoice ?? alert.runModal()
            if answer == .alertThirdButtonReturn { return false }
            if answer == .alertSecondButtonReturn { clearDrafts(prID: old) }
        }
        detailEpoch = UUID()
        activeDetailID = next
        for task in ciRequests.values { task.cancel() }
        ciRequests.removeAll(); ciCache.removeAll()
        preparedPRFiles.removeAll(); recentPRs.removeAll(); inlineAnchors.removeAll()
        threads.removeAll(); threadsLoadedAt.removeAll(); threadErrors.removeAll(); loadingThreads.removeAll()
        stackCache.removeAll(); stackErrors.removeAll(); loadingStacks.removeAll(); stackCommentCache.removeAll()
        myReviews.removeAll(); myReviewDates.removeAll()
        loadingPRs.removeAll(); commentNavigation = nil; threadExpansion.removeAll()
        openedPR = nil
        // Search metadata remains available; full PR contents do not.
        if !demo { for index in pulls.indices { pulls[index].files = []; pulls[index].descriptionText = nil } }
        filteredLists.removeAll()
        comments.removeAll { $0.posted }
        URLCache.shared.removeAllCachedResponses()
        CodeGem.clearCache()
        return true
    }
    func restore() async {
        do {
            if let path = UserDefaults.standard.string(forKey: "localRepositoryPath") { try await connectLocal(path) }
            else if let saved = try TokenVault.read() { try await connect(saved) }
        }
        catch { self.error = error.localizedDescription }
    }
    func connectLocal(_ path: String) async throws {
        guard !busy && !posting else { return }
        busy = true; defer { busy = false }
        let repository = try await LocalRepository.open(path)
        let api = GitHubClient(token: "", cliDirectory: repository.path)
        let user: APIUser = try await api.request("/user")
        let _: APIRepo = try await api.request("/repos/\(repository.name)")
        threads = [:]; threadErrors = [:]; openedPR = nil; hasSearchResults = false; page = 1; totalResults = 0; listRequest = UUID()
        generation += 1; token = ""; localRepository = repository; login = user.login; demo = false; pulls = []; repositories = [repository.name]
        PRLinkScope.remember(repository.name)
        UserDefaults.standard.set(repository.path, forKey: "localRepositoryPath")
        activity = "Connected to \(repository.name) through GitHub CLI."
        if automaticallyPreloadDirectory { Task { await preloadDirectory(repository.name) }; Task { await preloadPRs(repository.name) } }
    }
    func connect(_ value: String) async throws {
        guard !busy && !posting else { return }
        busy = true; defer { busy = false }
        let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let api = GitHubClient(token: clean)
        let user: APIUser = try await api.request("/user")
        try TokenVault.write(clean)
        UserDefaults.standard.removeObject(forKey: "localRepositoryPath"); localRepository = nil
        threads = [:]; threadErrors = [:]; openedPR = nil; hasSearchResults = false; page = 1; totalResults = 0; listRequest = UUID()
        generation += 1; token = clean; login = user.login; demo = false; pulls = []; repositories = []
        activity = "Signed in as \(user.login). Refresh or open a PR URL."
    }
    func disconnect() throws {
        guard !busy && !posting else { return }
        if localRepository == nil { try TokenVault.delete() }
        UserDefaults.standard.removeObject(forKey: "localRepositoryPath"); localRepository = nil
        threads = [:]; threadErrors = [:]; openedPR = nil; hasSearchResults = false; page = 1; totalResults = 0; listRequest = UUID()
        generation += 1; token = ""; login = ""; demo = true; pulls = fixtures; repositories = ["acme/orbit", "acme/compass"]
        activity = "Signed out. Local drafts retained for their original account."
    }
    private var filteredLists: [String: (pulls: [PullRequest], loadedAt: Date)] = [:]
    private func filteredListKey(section: String, repository: String) -> String {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        return account + "|" + section + "|" + repository.lowercased() + "|" + String(data: (try? encoder.encode(filters)) ?? Data(), encoding: .utf8)!
    }
    private func cachedFilteredList(section: String, repository: String) -> [PullRequest]? {
        guard let cached = filteredLists[filteredListKey(section: section, repository: repository)], Date().timeIntervalSince(cached.loadedAt) < 60 else { return nil }
        return cached.pulls
    }
    func canSearchCache(section: String, repository: String, text: String) -> Bool {
        let term = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !term.contains(":"), cachedFilteredList(section: section, repository: repository) != nil { return true }
        return (section == "Repositories" || (localRepository != nil && section == "All pull requests")) && !term.contains(":")
            && quickPRScope == account.lowercased() + ":" + repository.lowercased()
            && (!quickPRs.isEmpty || (!quickPRLoading && quickPRError == nil))
            && filters.lifecycle == .open && filters.reviewers.isEmpty && filters.draft == .any
            && filters.review == .any && filters.checks == .any
    }
    @discardableResult
    func applyCachedSearch(section: String, repository: String, text: String, requestedPage: Int = 1) -> Bool {
        guard canSearchCache(section: section, repository: repository, text: text) else { return false }
        listRequest = UUID() // Invalidate any older GitHub search still in flight.
        busy = false
        let term = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let names = authorNames
        let source = cachedFilteredList(section: section, repository: repository)
            ?? quickPRs.map { $0.pull(repository: repository) }
        let matches = source.filter {
            CachedPR.matches(CachedPR(number: $0.number, title: $0.title, author: $0.author), text: term, authors: filters.authors, authorName: names[$0.author.lowercased()])
        }
        let start = min(max(0, requestedPage - 1) * 50, matches.count)
        pulls = Array(matches.dropFirst(start).prefix(50))
        page = requestedPage; totalResults = matches.count; estimatedTotal = false; hasSearchResults = true
        activeSearchText = term; activeFilters = filters
        activity = "Showing \(pageLabel) cached PRs."
        return true
    }
    func refresh(section: String, repository: String, searchText: String = "", page requestedPage: Int = 1, force: Bool = false) async {
        guard !demo && !posting else { return }
        restoreFilters(repository: repository)
        if !force, applyCachedSearch(section: section, repository: localRepository?.name ?? repository, text: searchText, requestedPage: requestedPage) { return }
        let requestedFilters = filters
        let request = UUID()
        listRequest = request
        let version = generation
        busy = true
        defer { if listRequest == request { busy = false } }
        do {
            if let localRepository { repositories = [localRepository.name] }
            else if repositories.isEmpty {
                let repos: [APIRepo] = try await client.all("/user/repos?sort=updated")
                guard listRequest == request && version == generation else { return }
                repositories = repos.map(\.full_name)
            }
            if section == "Repositories" && !repositories.contains(repository) {
                pulls = []; totalResults = 0; page = 1; hasSearchResults = true; return
            }
            let scope = localRepository?.name ?? (section == "Repositories" ? repository : nil)
            let term = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            let queries = requestedFilters.queries(section: section, repository: scope, login: login, text: term)
            let results = try await client.searchAny(queries, page: requestedPage)
            guard listRequest == request && version == generation && !Task.isCancelled else { return }
            pulls = results.items.map { item in
                PullRequest(number: item.number, repository: item.repository_url.replacingOccurrences(of: "https://api.github.com/repos/", with: ""), title: item.title, author: item.user.login, requested: section == "Awaiting review", files: [])
            }
            for index in pulls.indices {
                if let metadata = quickPRs.first(where: { $0.number == pulls[index].number }), pulls[index].repository == (localRepository?.name ?? repository) {
                    pulls[index] = metadata.pull(repository: pulls[index].repository, requested: pulls[index].requested)
                }
            }
            page = requestedPage; totalResults = results.total_count; estimatedTotal = results.estimated; hasSearchResults = true; activeSearchText = term; activeFilters = requestedFilters
            activity = "Showing \(pageLabel) PRs • most recently updated first."
            let groups = Dictionary(grouping: pulls.filter { $0.additions == nil }, by: \.repository)
            for (repo, missing) in groups {
                do {
                    let metadata = try await client.prMetadata(repository: repo, numbers: missing.map(\.number))
                    guard listRequest == request && version == generation && !Task.isCancelled else { return }
                    let values = Dictionary(uniqueKeysWithValues: metadata.map { ($0.number, $0) })
                    for index in pulls.indices where pulls[index].repository == repo {
                        if let value = values[pulls[index].number] { pulls[index] = value.pull(repository: repo, requested: pulls[index].requested) }
                    }
                } catch { Diagnostics.shared.record("PR metrics: " + error.localizedDescription) }
            }
            await clearMergedLocalReviews(repository: scope)
            if term.isEmpty && requestedPage == 1 && !results.estimated && results.total_count <= 50 {
                if filteredLists.count >= 20 { filteredLists.removeAll() }
                filteredLists[filteredListKey(section: section, repository: localRepository?.name ?? repository)] = (pulls, Date())
            }
        } catch {
            if listRequest == request && version == generation && !Task.isCancelled { self.error = error.localizedDescription }
        }
    }
    func load(_ reference: PullRequest) async throws -> PullRequest {
        let epoch = detailEpoch
        let request = UUID()
        loadingPRs[reference.id] = request
        defer { if loadingPRs[reference.id] == request { loadingPRs.removeValue(forKey: reference.id) } }

        let started = Date()
        let api = client
        async let detail: APIPull = api.request("/repos/\(reference.repository)/pulls/\(reference.number)")
        async let changed: [APIFile] = api.all("/repos/\(reference.repository)/pulls/\(reference.number)/files")
        let (pull, files) = try await (detail, changed)
        guard epoch == detailEpoch, !Task.isCancelled else { throw CancellationError() }
        // Discover the stack alongside file preparation, but keep the PR loading
        // until both complete so navigation never appears after the diff is ready.
        let stackReference = PullRequest(number: pull.number, repository: reference.repository, title: pull.title, author: pull.user.login, requested: reference.requested, files: [], head: pull.head.sha, base: pull.base.ref, state: pull.state, descriptionText: pull.body)
        async let stack: () = loadStack(stackReference)
        let metadataTime = Date().timeIntervalSince(started)
        let preparedKey = account + "|" + reference.id + "|" + pull.head.sha + "|" + pull.base.sha
        if let cached = preparedPRFiles[preparedKey] {
            await stack
            guard epoch == detailEpoch, !Task.isCancelled else { throw CancellationError() }
            Diagnostics.shared.record("PERF PR \(reference.id): prepared cache hit, \(Int(metadataTime * 1000)) ms", level: "PERF")
            return PullRequest(number: pull.number, repository: reference.repository, title: pull.title, author: pull.user.login, requested: reference.requested, files: cached, head: pull.head.sha, base: pull.base.ref, state: pull.state, descriptionText: pull.body, additions: pull.additions, deletions: pull.deletions, createdAt: pull.created_at, closedAt: pull.closed_at)
        }
        // GitHub PR patches compare the merge base, not necessarily the base branch tip.
        let comparison: APIComparison? = try? await api.request("/repos/\(reference.repository)/compare/\(pull.base.sha)...\(pull.head.sha)")
        let baseSHA = comparison?.merge_base_commit.sha
        let local = localRepository?.name.lowercased() == reference.repository.lowercased() ? localRepository : nil
        let loaded = await withTaskGroup(of: (Int, ChangedFile, Bool).self) { group in
            func enqueue(_ index: Int) {
                let file = files[index]
                group.addTask {
                    var lines = file.patch.map(PatchParser.parse) ?? []
                    var usedLocal = false
                    if let local, let patch = try? await local.patch(base: pull.base.sha, head: pull.head.sha, file: file.filename), !patch.isEmpty {
                        let parsed = PatchParser.parse(patch)
                        if !parsed.isEmpty { lines = parsed; usedLocal = true }
                    }
                    async let oldSource = api.source(repository: reference.repository, commit: baseSHA, path: file.previous_filename ?? file.filename, local: local)
                    async let newSource = api.source(repository: reference.repository, commit: pull.head.sha, path: file.filename, local: local)
                    return await (index, ChangedFile(id: file.filename, lines: lines, oldSource: oldSource, newSource: newSource, additions: file.additions, deletions: file.deletions), usedLocal)
                }
            }
            var next = 0
            while next < min(4, files.count) { enqueue(next); next += 1 }
            var result: [(Int, ChangedFile, Bool)] = []
            while let item = await group.next() {
                result.append(item)
                if next < files.count { enqueue(next); next += 1 }
            }
            return result.sorted { $0.0 < $1.0 }
        }
        let changedFiles = loaded.map { $0.1 }
        let localCount = loaded.filter { $0.2 }.count
        // Warm every file before publishing the PR, so tree navigation does no parsing.
        for file in changedFiles {
            guard !Task.isCancelled else { throw CancellationError() }
            _ = CodeGem.highlighted(file, side: "LEFT")
            _ = CodeGem.highlighted(file, side: "RIGHT")
            await Task.yield()
        }
        func size(_ files: [ChangedFile]) -> Int {
            var total = 0
            for file in files {
                total += file.oldSource?.utf8.count ?? 0
                total += file.newSource?.utf8.count ?? 0
                for line in file.lines { total += line.text.utf8.count }
            }
            return total
        }
        await stack
        guard epoch == detailEpoch, !Task.isCancelled else { throw CancellationError() }
        let newBytes = size(changedFiles)
        if preparedPRFiles.count >= 8 || preparedPRFiles.values.reduce(0, { $0 + size($1) }) + newBytes > 64_000_000 { preparedPRFiles.removeAll() }
        if newBytes <= 64_000_000 { preparedPRFiles[preparedKey] = changedFiles }
        Diagnostics.shared.record("PERF PR \(reference.id): metadata \(Int(metadataTime * 1000)) ms, total prepared \(Int(Date().timeIntervalSince(started) * 1000)) ms, \(changedFiles.count) files", level: "PERF")
        if localRepository != nil { activity = "\(localCount) of \(files.count) diffs read from local commits; remaining patches from GitHub. Checkout unchanged." }
        return PullRequest(number: pull.number, repository: reference.repository, title: pull.title, author: pull.user.login, requested: reference.requested,
            files: changedFiles, head: pull.head.sha, base: pull.base.ref, state: pull.state, descriptionText: pull.body, additions: pull.additions, deletions: pull.deletions, createdAt: pull.created_at, closedAt: pull.closed_at)
    }
    // Publish the cached reference before fetching, so search can dismiss immediately.
    @discardableResult func prepareToOpen(_ reference: PullRequest) -> Bool {
        guard transitionDetail(to: reference.id) else { return false }
        if !demo { PRLinkScope.remember(reference.repository) }
        openedPR = recentPR(reference) ?? reference
        if !demo && recentPR(reference) == nil { loadingPRs[reference.id] = UUID() }
        return true
    }
    func select(_ id: String, force: Bool = false) async {
        guard !demo else { return }
        if !force && openedPR?.id == id && loadingPRs[id] == nil { return }
        guard let ref = (openedPR?.id == id ? openedPR : nil) ?? pulls.first(where: { $0.id == id }) else { return }
        let version = generation, epoch = detailEpoch
        do {
            let loaded: PullRequest
            if !force, let cached = recentPR(ref) { loaded = cached }
            else {
                loaded = try await load(ref)
                guard version == generation, epoch == detailEpoch else { return }
                if recentPRs.count >= 8 { recentPRs.removeAll() }
                recentPRs[account + "|" + id] = (loaded, Date())
            }
            guard version == generation, epoch == detailEpoch else { return }
            PRLinkScope.remember(loaded.repository)
            if openedPR?.id == id { openedPR = loaded }
            if let index = pulls.firstIndex(where: { $0.id == id }) { pulls[index] = loaded }
        } catch { if epoch == detailEpoch && !Task.isCancelled { self.error = error.localizedDescription } }
    }
    func referenceForURL(_ text: String) throws -> PullRequest {
        guard let input = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              let url = PRLink.githubURL(input), let number = Int(url.pathComponents[4]) else { throw GitHubFailure(message: "Enter https://github.com/owner/repository/pull/123") }
        let repo = "\(url.pathComponents[1])/\(url.pathComponents[2])"
        let id = "\(repo)#\(number)"
        if demo {
            guard let sample = fixtures.first(where: { $0.id == id }) else { throw GitHubFailure(message: "Sign in to open live GitHub pull requests.") }
            return sample
        }
        return PullRequest(number: number, repository: repo, title: "Loading pull request…", author: "", requested: false, files: [])
    }
    func openURL(_ text: String) async throws -> String {
        guard !busy && !posting else { throw GitHubFailure(message: "Wait for the current operation to finish.") }
        busy = true; defer { busy = false }
        let reference = try referenceForURL(text)
        guard transitionDetail(to: reference.id) else { throw CancellationError() }
        let repo = reference.repository, number = reference.number, id = reference.id
        if demo {
            guard fixtures.contains(where: { $0.id == id }) else { throw GitHubFailure(message: "Sign in to open live GitHub pull requests.") }
            return id
        }
        let loaded = try await load(.init(number: number, repository: repo, title: "", author: "", requested: false, files: []))
        openedPR = loaded
        return id
    }
    func loadThreads(_ pr: PullRequest, force: Bool = false) async {
        guard !loadingThreads.contains(pr.id), pr.number > 0 else { return }
        if demo { threads[pr.id] = []; return }
        let key = account + "|" + pr.id + "|" + pr.head
        if !force, threads[pr.id] != nil, let date = threadsLoadedAt[key], Date().timeIntervalSince(date) < 60 { return }
        let version = generation, epoch = detailEpoch
        loadingThreads.insert(pr.id); threadErrors[pr.id] = nil
        defer { if epoch == detailEpoch { loadingThreads.remove(pr.id) } }
        do {
            let loaded = try await client.reviewThreads(repository: pr.repository, number: pr.number)
            guard version == generation, epoch == detailEpoch else { return }
            threads[pr.id] = loaded; threadsLoadedAt[key] = Date()
        } catch { if version == generation && epoch == detailEpoch { threadErrors[pr.id] = error.localizedDescription } }
    }
    func threadAccess(_ thread: ReviewThread, pr: PullRequest) async throws -> ThreadAccessData.Node {
        guard !demo else { throw GitHubFailure(message: "Connect to GitHub to update conversations.") }
        let user: APIUser = try await client.request("/user")
        guard user.login == login else { throw GitHubFailure(message: "The active GitHub account changed. Reconnect before posting.") }
        let result: ThreadAccessData = try await client.graph("query($id:ID!) { node(id:$id) { ... on PullRequestReviewThread { viewerCanReply viewerCanResolve viewerCanUnresolve pullRequest { number repository { nameWithOwner } } } } }", variables: ["id": thread.id])
        guard let node = result.node, node.pullRequest.number == pr.number,
              node.pullRequest.repository.nameWithOwner.lowercased() == pr.repository.lowercased() else { throw GitHubFailure(message: "This conversation is no longer available on this PR.") }
        return node
    }
    func reply(_ text: String, thread: ReviewThread, pr: PullRequest) async throws {
        guard !posting else { throw GitHubFailure(message: "Another submission is in progress.") }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw GitHubFailure(message: "Enter a reply first.") }
        posting = true; defer { posting = false }
        let access = try await threadAccess(thread, pr: pr)
        guard access.viewerCanReply else { throw GitHubFailure(message: "GitHub does not allow you to reply to this thread.") }
        let result: ReplyResult = try await client.graph("mutation($id:ID!,$body:String!) { addPullRequestReviewThreadReply(input:{pullRequestReviewThreadId:$id,body:$body}) { comment { id } } }", variables: ["id": thread.id, "body": text])
        guard result.addPullRequestReviewThreadReply?.comment != nil else { throw GitHubFailure(message: "GitHub did not confirm the reply. Check GitHub before retrying.") }
        activity = "Reply posted to GitHub."
        await loadThreads(pr, force: true)
    }
    func setResolved(_ resolved: Bool, thread: ReviewThread, pr: PullRequest) async {
        guard !posting else { return }
        posting = true; resolvingThread = thread.id
        defer { posting = false; resolvingThread = nil }
        do {
            let access = try await threadAccess(thread, pr: pr)
            guard resolved ? access.viewerCanResolve : access.viewerCanUnresolve else { throw GitHubFailure(message: "GitHub does not allow this conversation action.") }
            let mutation = resolved ? "resolveReviewThread" : "unresolveReviewThread"
            let result: ResolutionResult = try await client.graph("mutation($id:ID!) { \(mutation)(input:{threadId:$id}) { thread { id isResolved } } }", variables: ["id": thread.id])
            let returned = resolved ? result.resolveReviewThread?.thread : result.unresolveReviewThread?.thread
            guard returned?.id == thread.id, returned?.isResolved == resolved else { throw GitHubFailure(message: "GitHub did not confirm the conversation update. Refresh before retrying.") }
            activity = resolved ? "Conversation resolved on GitHub." : "Conversation reopened on GitHub."
            await loadThreads(pr, force: true)
        } catch { self.error = error.localizedDescription }
    }
    func drafts(_ pr: PullRequest) -> [ReviewComment] { comments.filter { $0.pr == pr.id && $0.account == account && !$0.posted } }
    func add(_ body: String, target: CommentTarget, pr: PullRequest, immediately: Bool) async throws {
        let comment = ReviewComment(pr: pr.id, account: account, commit: pr.head, file: target.file, line: target.line, startLine: target.startLine, side: target.side, body: body, posted: false)
        // Save before network access so failed or uncertain submissions do not lose text.
        comments.append(comment)
        if immediately {
            try await send(pr: pr, event: "IMMEDIATE", summary: "", selected: [comment])
        } else { activity = "Draft saved on this Mac." }
    }
    func send(pr: PullRequest, event: String, summary: String, selected: [ReviewComment]) async throws {
        guard !posting else { throw GitHubFailure(message: "A submission is already in progress.") }
        posting = true; defer { posting = false }
        if !demo {
            if localRepository != nil {
                let currentUser: APIUser = try await client.request("/user")
                guard currentUser.login == login else { throw GitHubFailure(message: "The active gh account changed. Reconnect the local repository before submitting.") }
            }
            let current: APIPull = try await client.request("/repos/\(pr.repository)/pulls/\(pr.number)")
            guard current.head.sha == pr.head, selected.allSatisfy({ $0.commit == pr.head }) else {
                throw GitHubFailure(message: "The PR changed since these drafts were written. Refresh and recreate outdated comments against the new diff.")
            }
            if selected.count == 1 && summary.isEmpty && event == "IMMEDIATE" {
                let c = selected[0]
                try await client.post("/repos/\(pr.repository)/pulls/\(pr.number)/comments", payload: c.apiPayload.merging(["commit_id": pr.head], uniquingKeysWith: { _, new in new }))
            } else {
                try await client.post("/repos/\(pr.repository)/pulls/\(pr.number)/reviews", payload: ["commit_id": pr.head, "event": event, "body": summary, "comments": selected.map { $0.apiPayload }])
            }
        }
        if event == "APPROVE" { clearLocalReview(prID: pr.id) }
        if event != "IMMEDIATE" {
            let key = stackKey(pr)
            if event != "COMMENT" || myReviews[key] == nil { myReviews[key] = event == "APPROVE" ? "APPROVED" : event == "REQUEST_CHANGES" ? "CHANGES_REQUESTED" : "COMMENTED" }
            myReviewDates[key] = Date()
        }
        let ids = Set(selected.map(\.id))
        for index in comments.indices where ids.contains(comments[index].id) { comments[index].posted = true }
        activity = demo ? "Review simulated locally. Nothing sent to GitHub." : "Submitted to GitHub."
    }
}

#if !VERIFY
@MainActor final class PRViewerApplicationDelegate: NSObject, NSApplicationDelegate {
    func applicationWillTerminate(_ notification: Notification) { LocalReviewSession.clearAll() }
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        if let url = Bundle.main.url(forResource: "PRViewer", withExtension: "icns"), let icon = NSImage(contentsOf: url) {
            NSApplication.shared.applicationIconImage = icon
        }
    }
}
@main struct PRViewerApp: App {
    @NSApplicationDelegateAdaptor(PRViewerApplicationDelegate.self) private var applicationDelegate
    @AppStorage("appAppearance") private var appearance = "dark"
    @State private var syntaxThemeRevision = 0
    @StateObject private var appUpdater = AppUpdater()
    private func applyAppearance() {
        NSApp.appearance = appearance == "system" ? nil : NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
        for window in NSApp.windows { window.backgroundColor = NSColor(AppTheme.surface) }
    }
    init() { LocalReviewSession.clearAll(); Diagnostics.shared.startSession() }
    var body: some Scene {
        WindowGroup("PR Viewer") { ReviewWorkspace().font(AppTheme.font(13)).foregroundStyle(AppTheme.text).tint(AppTheme.secondary).buttonStyle(AppButtonStyle()).textFieldStyle(AppTextFieldStyle()).frame(minWidth: 1100, minHeight: 650).background(AppTheme.surface)
            .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
            .onOpenURL { IncomingPRLink.shared.receive($0) }
            .environment(\.openURL, OpenURLAction { BrowserLinks.open($0) })
            .environment(\.syntaxThemeRevision, syntaxThemeRevision)
            .onReceive(NotificationCenter.default.publisher(for: .editorSyntaxThemeChanged)) { _ in syntaxThemeRevision = EditorSyntaxTheme.revision }
            .task { applyAppearance() }
            .onChange(of: appearance) { _, _ in applyAppearance() } }
            .handlesExternalEvents(matching: ["*"])
            .windowStyle(.hiddenTitleBar)
            .defaultSize(width: 1440, height: 900)
            .commands {
                CommandGroup(after: .appInfo) {
                    Button("Browser Extensions…") { BrowserExtensionSetup.show() }
                    Button("Check for Updates…") { appUpdater.checkForUpdates() }
                        .disabled(!appUpdater.canCheckForUpdates)
                }
                ReviewMenuCommands()
                CommandMenu("Appearance") {
                    Button("Diff syntax highlighting…") { EditorSyntaxTheme.show() }
                    Divider()
                    ForEach(["light", "dark", "system"], id: \.self) { mode in
                        Toggle(mode.capitalized, isOn: Binding(get: { appearance == mode }, set: { selected in if selected { appearance = mode } }))
                    }
                }
            }
        Settings { LinkRoutingSettings() }
    }
}
#endif
struct CommentTarget: Identifiable {
    let id = UUID()
    let file: String
    let line: Int
    var startLine: Int? = nil
    let side: String
}
struct ReviewWorkspace: View {
    enum FocusTarget: Hashable { case search, pullRequests, files }
    @FocusState private var focus: FocusTarget?

    @State private var store = ReviewStore()
    @State private var incomingLink = IncomingPRLink.shared
    @State private var workspaceReady = false
    private var canOpenIncomingLink: Bool {
        workspaceReady && !store.posting && !showReview && !showQuickSearch && !showURL && !showFilters && !showAccount && !showRepository && target == nil && store.replyEditorCount == 0
    }
    private func openIncomingLink() {
        guard canOpenIncomingLink, let url = incomingLink.pending else { return }
        incomingLink.pending = nil
        do {
            let reference = try store.referenceForURL(url.absoluteString)
            guard store.prepareToOpen(reference) else { return }
            selectedPR = reference.id; selectedFile = nil; detailTab = "Diff"; openRequest = UUID()
        } catch { store.error = error.localizedDescription }
    }
    @State private var selectedPRStorage: String? = "acme/orbit#142"
    private var selectedPR: String? {
        get { selectedPRStorage }
        nonmutating set {
            guard newValue == selectedPRStorage || store.transitionDetail(to: newValue) else { return }
            selectedPRStorage = newValue
        }
    }
    @AppStorage("prSidebarCollapsed") private var sidebarCollapsed = false
    @AppStorage("fileTreeCollapsed") private var treeCollapsed = false
    @State private var sidebarWidth: CGFloat?
    @State private var treeWidth: CGFloat?
    @State private var diagramPreview = false
    @State private var rawMarkdownFiles: Set<String> = []
    @State private var selectedFile: String? = "Sources/RepositoryStore.swift"
    @State private var section = "Repositories"
    @State private var repository = "acme/orbit"
    @State private var query = ""
    private var fileCommentCounts: [String: Int] {
        var counts: [String: Int] = [:]
        for thread in store.threads[pr.id] ?? [] {
            counts[thread.path, default: 0] += thread.comments.nodes.count
        }
        for draft in store.comments where draft.pr == pr.id && draft.account == store.account {
            counts[draft.file, default: 0] += 1
        }
        return counts
    }
    @State private var unified = true
    @State private var detailTab = "Diff"
    @State private var target: CommentTarget?
    @State private var showReview = false
    @State private var showFilters = false
    @State private var showURL = false
    @State private var showQuickSearch = false
    @State private var openRequest = UUID()
    @State private var copiedPR = ""
    @State private var url = ""
    @State private var urlError = ""
    @State private var showAccount = false
    @State private var openRepositoryAfterAccount = false
    @State private var opening = false
    @State private var repositoryPath = UserDefaults.standard.string(forKey: "localRepositoryPath") ?? ""
    @State private var showRepository = false
    @State private var skipSectionRefresh = false
    @State private var gutterFrames: [String: CGRect] = [:]
    @State private var dragFile = ""
    @State private var dragSide = ""
    @State private var dragRange: LineRange?
    @State private var collapsedFolders: Set<String> = []
    @State private var threadHeights: [String: CGFloat] = [:]
    @State private var collapsedDiffs: Set<String> = []
    @State private var expandedReviewed: Set<String> = []
    @State private var reviewProgress = FileReviewProgress.load()
    var reviewKey: String { FileReviewProgress.key(account: store.account, pr: pr) }
    func isReviewed(_ path: String) -> Bool { reviewProgress.contains(path, key: reviewKey) }
    func isExpanded(_ path: String) -> Bool { !collapsedDiffs.contains(path) && (!isReviewed(path) || expandedReviewed.contains(path)) }
    func markReviewed(_ path: String, _ value: Bool) {
        reviewProgress.set(path, reviewed: value, key: reviewKey); reviewProgress.save()
        expandedReviewed.remove(path); collapsedDiffs.remove(path)
        if value, let next = reviewProgress.nextUnreviewed(after: path, paths: pr.files.map(\.id), key: reviewKey) {
            let parts = next.split(separator: "/")
            for count in 1..<max(1, parts.count) {
                collapsedFolders.remove(parts.prefix(count).joined(separator: "/"))
            }
            selectedFile = next; detailTab = "Diff"
            collapsedDiffs.remove(next)
        }
    }
    var pr: PullRequest { (store.openedPR?.id == selectedPR ? store.openedPR : nil) ?? store.pulls.first { $0.id == selectedPR } ?? PullRequest(number: 0, repository: "", title: "Select a pull request", author: "", requested: false, files: []) }
    var isLoadingPR: Bool { selectedPR.map { store.loadingPRs[$0] != nil } ?? false }
    var file: ChangedFile { pr.files.first { $0.id == selectedFile } ?? ChangedFile(id: "No file selected", lines: []) }
    var visiblePRs: [PullRequest] {
        if !store.demo { return store.pulls }
        return store.pulls.filter { item in
            (!store.demo || section != "Awaiting review" || item.requested) &&
            (section != "Repositories" || item.repository == repository) &&
            (query.isEmpty || "\(item.title) \(item.repository) \(item.id)".localizedCaseInsensitiveContains(query))
        }
    }
    private func paneButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).frame(width: 24, height: 24).contentShape(Rectangle()) }
            .buttonStyle(.plain).foregroundStyle(AppTheme.secondary).help(title).accessibilityLabel(title)
    }
    private func collapsedPane(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            paneButton(title, icon: icon, action: action).padding(.top, 12)
            Spacer(minLength: 0)
        }.frame(width: 32).frame(maxHeight: .infinity).background(AppTheme.surface)
    }
    private func focusPane(_ target: FocusTarget) {
        if target == .files { treeCollapsed = false } else { sidebarCollapsed = false }
        DispatchQueue.main.async { focus = target }
    }
    private var workspaceColumns: some View {
        GeometryReader { geometry in
        let defaultSidebar = min(400, max(200, geometry.size.width * 0.16))
        let defaultTree = max(200, geometry.size.width / 3 - defaultSidebar)
        let sidebarSize = min(sidebarWidth ?? defaultSidebar, max(200, geometry.size.width - (treeCollapsed ? 32 : 200) - 500))
        let treeSize = min(treeWidth ?? defaultTree, max(200, geometry.size.width - (sidebarCollapsed ? 32 : sidebarSize) - 500))
        HStack(spacing: 0) {
            if !sidebarCollapsed {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 6) {
                    AppSelect(title: "Repository", selection: $repository, options: store.repositories.map { ($0, $0) })
                    paneButton("Hide PR sidebar", icon: "sidebar.left") { sidebarCollapsed = true }
                }
                TextField("Search all PRs…", text: $query)
                    .focused($focus, equals: .search)
                    .help("Search cached open PRs by number, title, author name, or username. Advanced qualifiers and status filters search GitHub.")
                    .onChange(of: query) { _, text in
                        if store.applyCachedSearch(section: section, repository: store.localRepository?.name ?? repository, text: text) { selectedPR = nil }
                    }
                    .onSubmit { Task { selectedPR = nil; await store.refresh(section: section, repository: repository, searchText: query) } }
                HStack {
                    Button("Account…") { showAccount = true }
                    Button { refreshWorkspace() } label: {
                        HStack(spacing: 6) {
                            ZStack {
                                Image(systemName: "arrow.clockwise").opacity(store.busy ? 0 : 1)
                                if store.busy { ProgressView().controlSize(.mini).scaleEffect(0.8) }
                            }.frame(width: 14, height: 14)
                            Text("Refresh")
                        }
                    }.disabled(store.demo || store.busy || store.posting)
                }
                Button("Open local repository…", systemImage: "folder") { showRepository = true }
                Button("Open PR URL…", systemImage: "link") { showURL = true }
                HStack(spacing: 8) {
                    let filterName = store.activeFilterSetName(repository: repository)
                    Button(filterName ?? "Filters…", systemImage: store.filters.isDefault ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill") { showFilters = true }
                        .lineLimit(1).help(filterName ?? "Filters").disabled(store.demo || store.posting)
                    Spacer(minLength: 0)
                    Button {
                        selectedPR = nil
                        store.applyFilters(PRFilters(), repository: repository)
                    } label: { Image(systemName: "arrow.counterclockwise") }
                    .accessibilityLabel("Reset filters").help("Reset filters")
                    .disabled(store.demo || store.posting || (store.filters.isDefault && store.activeFilterSetID == nil))
                }
                if !store.demo && store.hasSearchResults {
                    HStack {
                        Button { changePage(store.page - 1) } label: { Image(systemName: "chevron.left") }.help("Previous 50 PRs").disabled(store.page <= 1 || store.busy || store.posting || (query.trimmingCharacters(in: .whitespacesAndNewlines) != store.activeSearchText || store.filters != store.activeFilters))
                        Spacer()
                        Text(store.pageLabel).font(.caption).monospacedDigit()
                        Spacer()
                        Button { changePage(store.page + 1) } label: { Image(systemName: "chevron.right") }.help("Next 50 PRs").disabled(!store.canNextPage || store.busy || store.posting || (query.trimmingCharacters(in: .whitespacesAndNewlines) != store.activeSearchText || store.filters != store.activeFilters))
                    }
                    if store.totalResults > 1000 { Text("Only the first 1,000 matches are browsable. Narrow your search for more.").font(.caption2).foregroundStyle(AppTheme.secondary) }
                }
                ScrollViewReader { proxy in
                List(visiblePRs, selection: Binding(get: { selectedPR }, set: { selectedPR = $0 })) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.title).fontWeight(.medium)
                        Text("\(item.repository) #\(String(item.number))").font(.caption).foregroundStyle(AppTheme.secondary)
                        Text("by \(store.authorLabel(item.author))").font(.caption2).foregroundStyle(AppTheme.secondary)
                        PRMetrics(pr: item, stack: store.stackPosition(item))
                    }.padding(.vertical, 6).tag(item.id).id(item.id).help(item.title)
                }.listStyle(.sidebar).scrollContentBackground(.hidden).background(AppTheme.surface).focusable(!visiblePRs.isEmpty).focused($focus, equals: .pullRequests)
                    .onChange(of: selectedPR) { _, id in if let id { proxy.scrollTo(id) } }
                    .onAppear { if let selectedPR { proxy.scrollTo(selectedPR) } }
                }
                if !store.demo && !store.busy && visiblePRs.isEmpty { Text(store.hasSearchResults ? "No matching pull requests" : "No PRs loaded. Refresh or open a PR.").font(.caption).foregroundStyle(AppTheme.secondary) }
            }.padding().background(AppTheme.surface)
                .overlay(alignment: .trailing) { Rectangle().fill(AppTheme.divider).frame(width: 1).ignoresSafeArea(.container, edges: .top).allowsHitTesting(false) }
                .frame(width: sidebarSize)
            } else {
                collapsedPane("Show PR sidebar", icon: "sidebar.left") { sidebarCollapsed = false }
            }
            WorkspacePaneDivider(width: Binding(get: { sidebarSize }, set: { sidebarWidth = $0 }), maximum: max(200, geometry.size.width - (treeCollapsed ? 32 : treeSize) - 500), enabled: !sidebarCollapsed)
            if !treeCollapsed {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Changed files").font(AppTheme.font(13, weight: .medium)).foregroundStyle(AppTheme.secondary)
                        Spacer()
                        paneButton("Hide file tree", icon: "sidebar.leading") { treeCollapsed = true }
                    }
                    HStack {
                        Text(isLoadingPR ? "Loading files…" : "\(pr.files.filter { isReviewed($0.id) }.count)/\(pr.files.count) reviewed").font(AppTheme.font(17, weight: .semibold))
                        Spacer()
                        let tests = FileReviewProgress.testFiles(in: pr.files.map(\.id))
                        Button {
                            reviewProgress.toggleTests(in: pr.files.map(\.id), key: reviewKey)
                            reviewProgress.save()
                            expandedReviewed.subtract(tests); collapsedDiffs.subtract(tests)
                        } label: {
                            HStack(spacing: 6) {
                                ReviewEyeIcon(closed: !tests.isEmpty && tests.allSatisfy { isReviewed($0) })
                                Text("Tests")
                            }
                        }
                        .disabled(isLoadingPR || tests.isEmpty)
                        .help(!tests.isEmpty && tests.allSatisfy { isReviewed($0) } ? "Unmark all Elixir test files" : "Mark all Elixir test files reviewed")
                    }
                }.padding()
                Divider()
                ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                    let commentCounts = fileCommentCounts
                    ForEach(FileTreeEntry.rows(paths: pr.files.map(\.id), collapsed: collapsedFolders)) { entry in
                        HStack(spacing: 6) {
                            if entry.folder {
                                Button {
                                    if !collapsedFolders.insert(entry.id).inserted { collapsedFolders.remove(entry.id) }
                                } label: {
                                    HStack(spacing: 4) {
                                        FolderStateIcon(open: !collapsedFolders.contains(entry.id))
                                        Text(entry.name).font(AppTheme.font(11)).foregroundStyle(AppTheme.folder).lineLimit(1)
                                    }.contentShape(Rectangle())
                                }.buttonStyle(.plain).accessibilityLabel("Toggle folder " + entry.id)
                            } else {
                                Image(systemName: isReviewed(entry.id) ? "checkmark.circle.fill" : "doc.text")
                                    .foregroundStyle(isReviewed(entry.id) ? AppTheme.success : AppTheme.secondary)
                                Text(entry.name).lineLimit(1)
                                Spacer(minLength: 0)
                                if let count = commentCounts[entry.id], count > 0 {
                                    HStack(spacing: 3) {
                                        Image(systemName: "text.bubble").font(.system(size: 10))
                                        Text(String(count)).font(AppTheme.font(10)).monospacedDigit()
                                    }.foregroundStyle(AppTheme.secondary)
                                        .help("\(count) comment\(count == 1 ? "" : "s"), including replies and local drafts")
                                        .accessibilityElement(children: .ignore)
                                        .accessibilityLabel("\(count) comments")
                                }
                                if let changed = pr.files.first(where: { $0.id == entry.id }) {
                                    LineChanges(additions: changed.addedLines, deletions: changed.removedLines).font(AppTheme.font(10))
                                }
                                Button { markReviewed(entry.id, !isReviewed(entry.id)) } label: {
                                    ReviewEyeIcon(closed: isReviewed(entry.id))
                                        .foregroundStyle(isReviewed(entry.id) ? AppTheme.success : AppTheme.secondary)
                                }.buttonStyle(.plain).frame(width: 22, height: 24).contentShape(Rectangle())
                                    .help(isReviewed(entry.id) ? "Mark as unreviewed" : "Mark as reviewed")
                                    .accessibilityLabel((isReviewed(entry.id) ? "Mark unreviewed " : "Mark reviewed ") + entry.id)
                            }
                        }.font(AppTheme.font(12))
                            .padding(.leading, CGFloat(entry.depth) * 9).frame(height: 28)
                            .overlay(alignment: .leading) {
                                HStack(spacing: 0) {
                                    ForEach(0..<entry.depth, id: \.self) { _ in
                                        Rectangle().fill(AppTheme.divider).frame(width: 0.5)
                                            .frame(width: 9, alignment: .leading)
                                    }
                                }.allowsHitTesting(false)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                            .background(selectedFile == entry.id ? AppTheme.selected : .clear)
                            .onTapGesture { if !entry.folder { selectedFile = entry.id; detailTab = "Diff"; collapsedDiffs.remove(entry.id); expandedReviewed.insert(entry.id) } }
                            .id(entry.id).help(entry.id)
                    }
                    }.padding(.horizontal, 8)
                }.background(AppTheme.surface).focusable(!pr.files.isEmpty).focusEffectDisabled().focused($focus, equals: .files)
                    .onKeyPress(.downArrow) { moveFile(1); return .handled }
                    .onKeyPress(.upArrow) { moveFile(-1); return .handled }
                    .onChange(of: store.commentNavigation?.id) { _, _ in
                        if let request = store.commentNavigation, request.pr == pr.id { diagramPreview = false; rawMarkdownFiles.insert(request.file); selectedFile = request.file; detailTab = "Diff"; collapsedDiffs.remove(request.file); expandedReviewed.insert(request.file) }
                    }
                    .onAppear { if let selectedFile { proxy.scrollTo(selectedFile) } }
                    .onChange(of: selectedFile) { _, id in
                        diagramPreview = false
                        if let id, !id.hasPrefix("folder:") {
                            let parts = id.split(separator: "/")
                            for count in 1..<max(1, parts.count) { collapsedFolders.remove(parts.prefix(count).joined(separator: "/")) }
                            proxy.scrollTo(id)
                        }
                    }
                }.opacity(isLoadingPR ? 0 : 1).disabled(isLoadingPR)
                    .overlay {
                        if isLoadingPR { ProgressView("Loading files…").controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity) }
                    }

            }.background(AppTheme.surface).frame(width: treeSize)
            } else {
                collapsedPane("Show file tree", icon: "folder") { treeCollapsed = false }
            }
            WorkspacePaneDivider(width: Binding(get: { treeSize }, set: { treeWidth = $0 }), maximum: max(200, geometry.size.width - (sidebarCollapsed ? 32 : sidebarSize) - 500), enabled: !treeCollapsed)
            Group {
            if selectedPR == nil {
                Text("Select a pull request").font(AppTheme.font(15)).foregroundStyle(AppTheme.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(AppTheme.surface)
            } else {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(pr.state.capitalized, systemImage: "arrow.triangle.pull").foregroundStyle(AppTheme.success).font(AppTheme.font(15, weight: .medium))
                        Text("\(pr.repository) #\(String(pr.number))").foregroundStyle(AppTheme.secondary).font(AppTheme.font(15, weight: .medium))
                        Spacer()
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString("https://github.com/\(pr.repository)/pull/\(pr.number)", forType: .string)
                            copiedPR = pr.id
                            Task { try? await Task.sleep(for: .seconds(2)); if copiedPR == pr.id { copiedPR = "" } }
                        } label: { Label(copiedPR == pr.id ? "Copied" : "Copy Link", systemImage: copiedPR == pr.id ? "checkmark" : "link") }
                            .buttonStyle(AppButtonStyle(large: true)).foregroundStyle(AppTheme.secondary).help("Copy pull request link").accessibilityLabel("Copy pull request link")
                        Button {
                            if let url = URL(string: "https://github.com/\(pr.repository)/pull/\(pr.number)") { _ = BrowserLinks.open(url) }
                        } label: { Image(systemName: "arrow.up.right.square").frame(width: 18, height: 18) }
                        .buttonStyle(AppButtonStyle(large: true)).help("Open pull request on GitHub in browser").accessibilityLabel("Open pull request on GitHub in browser").disabled(pr.number == 0)
                        if let status = store.myReviewLabel(pr) { Label(status, systemImage: store.myReview(pr) == "APPROVED" ? "checkmark.circle.fill" : "text.bubble").foregroundStyle(store.myReview(pr) == "APPROVED" ? AppTheme.success : AppTheme.secondary) }
                        Button(store.myReviewLabel(pr) != nil && store.drafts(pr).isEmpty ? "Review again" : "Finish review (\(store.drafts(pr).count))") { showReview = true }.buttonStyle(AppButtonStyle(primary: true, large: true)).disabled(pr.number == 0 || pr.files.isEmpty || store.posting)
                    }.font(.callout)
                    HStack(spacing: 10) {
                        Text(pr.title).font(AppTheme.font(19, weight: .semibold))
                        if let stack = store.stack(pr), stack.members.count > 1 {
                            Button("Up", systemImage: "arrow.up") { if let next = stack.neighbor(of: pr.number, offset: 1) { openStackPR(next.number, tab: detailTab) } }
                                .disabled(stack.neighbor(of: pr.number, offset: 1) == nil || store.busy || store.posting).help("Up stack toward the top")
                            Button("Down", systemImage: "arrow.down") { if let next = stack.neighbor(of: pr.number, offset: -1) { openStackPR(next.number, tab: detailTab) } }
                                .disabled(stack.neighbor(of: pr.number, offset: -1) == nil || store.busy || store.posting).help("Down stack toward the base")
                        }
                    }
                    HStack(spacing: 12) {
                        Text(pr.number == 0 ? "Open a PR URL or select a pull request from the sidebar." : "\(store.authorLabel(pr.author)) → \(pr.base)" ).font(.caption).foregroundStyle(AppTheme.secondary)
                        PRMetrics(pr: pr, stack: store.stackPosition(pr))
                    }
                }.padding(.horizontal, 16).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading).background(AppTheme.surface)
                Divider()
                HStack(spacing: 12) {
                    AppSegments(title: "PR detail", selection: $detailTab, options: [("Diff", "Diff"), ("Description", "Description"), ("Conversations", "Conversations"), ("CI", "CI")] + ((store.stack(pr)?.members.count ?? 0) > 1 ? [("Stack", "Stack")] : [])).frame(width: (store.stack(pr)?.members.count ?? 0) > 1 ? 540 : 450)
                    Spacer(minLength: 0)
                    if detailTab == "Diff" {
                        AppSegments(title: "Diff view", selection: $unified, options: [("Split", false), ("Unified", true)]).frame(width: 180)
                    }
                }.padding(.horizontal, 12).padding(.vertical, 8)
                if isLoadingPR {
                    ProgressView("Loading PR…").controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if detailTab == "Description" {
                    PRDescriptionView(pr: pr)
                } else if detailTab == "Stack" {
                    StackView(store: store, pr: pr) { number, tab in openStackPR(number, tab: tab) }
                } else if detailTab == "CI" {
                    PRCIView(store: store, pr: pr)
                } else if detailTab == "Conversations" {
                    ConversationsView(store: store, pr: pr, selectedFile: selectedFile) { path in selectedFile = path; collapsedDiffs.remove(path); expandedReviewed.insert(path); detailTab = "Diff" }
                } else {
                if store.loadingThreads.contains(pr.id) {
                    ProgressView("Loading conversations…").controlSize(.small).padding(8)
                }
                if let failure = store.threadErrors[pr.id] {
                    HStack {
                        Text(failure).font(.caption).foregroundStyle(.red)
                        Button("Retry conversations") { Task { await store.loadThreads(pr) } }
                    }.padding(8)
                }
                Divider()
                GeometryReader { geometry in
                    VStack(alignment: .leading, spacing: 0) {
                        if pr.files.contains(where: { $0.id == selectedFile }) {
                            VStack(alignment: .leading, spacing: 0) {
                                HStack {
                                    Button {
                                        if isExpanded(file.id) { collapsedDiffs.insert(file.id); expandedReviewed.remove(file.id) }
                                        else { collapsedDiffs.remove(file.id); expandedReviewed.insert(file.id) }
                                    } label: {
                                        Label(file.id, systemImage: isExpanded(file.id) ? "chevron.down" : "chevron.right")
                                            .font(AppTheme.font(13, weight: .medium))
                                    }.buttonStyle(.plain)
                                    LineChanges(additions: file.addedLines, deletions: file.removedLines).font(.caption)
                                    Spacer()
                                    if MarkdownFilePreview.supports(file.id) {
                                        AppSegments(title: "Markdown display", selection: Binding(get: { !rawMarkdownFiles.contains(file.id) }, set: { if $0 { rawMarkdownFiles.remove(file.id) } else { rawMarkdownFiles.insert(file.id) } }), options: [("Rendered", true), ("Raw", false)]).frame(width: 170)
                                    } else if !MermaidDocument.diagrams(source: file.newSource, path: file.id).isEmpty || !MermaidDocument.diagrams(source: file.oldSource, path: file.id).isEmpty {
                                        Button(diagramPreview ? "Raw diff" : "Preview") { diagramPreview.toggle() }.help("Toggle Mermaid diagram preview")
                                    }
                                    Toggle("Reviewed", isOn: Binding(get: { isReviewed(file.id) }, set: { markReviewed(file.id, $0) }))
                                        .toggleStyle(.checkbox).tint(AppTheme.success)
                                }.padding(.horizontal, 12).padding(.vertical, 8).background(AppTheme.subtle)
                                if isExpanded(file.id) && !(store.myReview(pr) == "APPROVED" && !expandedReviewed.contains(file.id)) {
                                    if MarkdownFilePreview.supports(file.id) && !rawMarkdownFiles.contains(file.id) { MarkdownFilePreview(file: file) }
                                    else if diagramPreview && (!MermaidDocument.diagrams(source: file.newSource, path: file.id).isEmpty || !MermaidDocument.diagrams(source: file.oldSource, path: file.id).isEmpty) { MermaidFilePreview(file: file) }
                                    else { diffBody(file, availableWidth: geometry.size.width) }
                                }
                                else if store.myReview(pr) == "APPROVED" || (!pr.files.isEmpty && pr.files.allSatisfy({ isReviewed($0.id) })) {
                                    VStack(spacing: 16) {
                                        Image(systemName: "checkmark.circle").font(.system(size: 32)).foregroundStyle(AppTheme.success)
                                        Text(store.myReviewLabel(pr) ?? "All files reviewed").font(AppTheme.font(21, weight: .semibold))
                                        Button(store.myReviewLabel(pr) != nil && store.drafts(pr).isEmpty ? "Review again" : "Finish review (\(store.drafts(pr).count))") { showReview = true }
                                            .buttonStyle(AppButtonStyle(primary: true, large: true))
                                            .disabled(pr.number == 0 || store.posting)
                                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                                } else { Spacer(minLength: 0) }
                            }
                        } else {
                            Text("Select a file").foregroundStyle(AppTheme.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }.id(file.id).focusable(false).defaultScrollAnchor(.topLeading)
                }
                }
                Spacer(minLength: 0)
            }
            }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        }
    }
    var body: some View {
        VStack(spacing: 0) {
        workspaceColumns
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        Divider()
        DiagnosticStatusBar(activity: store.activity).fixedSize(horizontal: false, vertical: true).background(AppTheme.surface)
        }
        .onPreferenceChange(ThreadHeightKey.self) { threadHeights = $0 }
        .onPreferenceChange(GutterFrames.self) { gutterFrames = $0 }
        .toolbar(removing: .sidebarToggle)
        .focusedSceneValue(\.workspaceActions, workspaceActions)
        .onChange(of: pr.files.map(\.id)) { _, ids in
            if selectedFile == nil || !ids.contains(selectedFile ?? "") { selectedFile = ids.first }
        }
        .onChange(of: incomingLink.pending) { _, _ in openIncomingLink() }
        .onChange(of: canOpenIncomingLink) { _, ready in if ready { openIncomingLink() } }
        .onChange(of: target != nil || showReview || store.replyEditorCount > 0, initial: true) { _, editing in
            AppUpdateSafety.editorOpen = editing
        }
        .task {
            AppUpdateSafety.store = store
            guard !workspaceReady else { return }
            await store.restore()
            if !store.demo {
                selectedPR = nil
                if let local = store.localRepository {
                    skipSectionRefresh = section != "Repositories"; section = "Repositories"; repository = local.name
                }
                await store.refresh(section: section, repository: repository)
            }
            workspaceReady = true
        }
        .task(id: pr.id + pr.head) {
            await store.loadMyReview(pr)
        }
        .onChange(of: pr.id) { _, _ in
            if detailTab == "Stack" && store.stack(pr) == nil { detailTab = "Diff" }
        }
        .onChange(of: store.localReviewVersion) { _, _ in reviewProgress = FileReviewProgress.load() }
        .onChange(of: reviewKey) { _, _ in rawMarkdownFiles = []; collapsedDiffs = []; expandedReviewed = []; collapsedFolders = [] }
        .task(id: pr.id + pr.head) { if pr.number > 0 && (store.demo || pr.head != "demo") { await store.loadThreads(pr) } }
        .onChange(of: selectedPR) { _, value in
            selectedFile = nil
        }
        .task(id: "\(selectedPR ?? "")|\(openRequest)") {
            guard let id = selectedPR else { return }
            await store.select(id)
            if selectedPR == id && selectedFile == nil { selectedFile = pr.files.first?.id }
        }
        .task(id: "\(section)|\(repository)|\(query)|\(store.filters)") {
            guard !store.demo else { return }
            if skipSectionRefresh { skipSectionRefresh = false; return }
            if !store.canSearchCache(section: section, repository: store.localRepository?.name ?? repository, text: query) {
                do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            }
            selectedPR = nil
            await store.refresh(section: section, repository: repository, searchText: query)
        }
        .onChange(of: store.quickPRVersion) { _, _ in
            if selectedPR == nil { store.applyCachedSearch(section: section, repository: store.localRepository?.name ?? repository, text: query) }
        }
        .onChange(of: store.repositories) { _, names in
            if !names.contains(repository), let first = names.first { repository = first }
        }
        .sheet(isPresented: $showRepository) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Open local repository").font(AppTheme.font(21, weight: .semibold))
                Text("Uses your existing GitHub CLI access. Your checkout and branches stay unchanged.").frame(width: 500, alignment: .leading)
                TextField("Repository folder", text: $repositoryPath).textFieldStyle(.roundedBorder)
                Button("Choose folder…") {
                    let panel = NSOpenPanel(); panel.canChooseDirectories = true; panel.canChooseFiles = false
                    if panel.runModal() == .OK, let url = panel.url { repositoryPath = url.path }
                }
                if !urlError.isEmpty { Text(urlError).foregroundStyle(.red) }
                HStack {
                    Button("Cancel") { showRepository = false }.keyboardShortcut(.cancelAction).disabled(store.busy)
                    Spacer()
                    if store.busy { ProgressView().controlSize(.small) }
                    Button("Connect with gh") {
                        Task {
                            do {
                                try await store.connectLocal(repositoryPath)
                                showRepository = false; urlError = ""; selectedPR = nil
                                section = "Repositories"; repository = store.localRepository?.name ?? repository
                                await store.refresh(section: "Repositories", repository: repository)
                            } catch { urlError = error.localizedDescription }
                        }
                    }.buttonStyle(AppButtonStyle(primary: true)).disabled(store.busy || store.posting)
                }
            }.padding(24).appAppearance().interactiveDismissDisabled(store.busy)
        }
        .sheet(isPresented: $showFilters) {
            PRFilterEditor(filters: store.filters, activeSetID: store.activeFilterSetID, login: store.login, repository: store.localRepository?.name ?? repository,
                directory: store.directoryEntries, directoryLoading: store.directoryLoading, directoryWarning: store.directoryWarning,
                reloadDirectory: { Task { await store.preloadDirectory(store.localRepository?.name ?? repository, force: true) } }) { value, savedSetID in
                selectedPR = nil
                store.applyFilters(value, repository: repository, savedSetID: savedSetID)
            }
        }
        .sheet(isPresented: $showAccount, onDismiss: {
            if openRepositoryAfterAccount { openRepositoryAfterAccount = false; showRepository = true }
        }) { AccountView(store: store, openRepository: { openRepositoryAfterAccount = true }).appAppearance() }
        .alert("GitHub", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) { Button("OK") { store.error = nil } } message: { Text(store.error ?? "") }
        .sheet(item: $target) { target in
            CommentComposer(target: target, demo: store.demo, suggestion: suggestionSource(target)) { body, posted in
                try await store.add(body, target: target, pr: pr, immediately: posted)
            }.appAppearance()
        }
        .sheet(isPresented: $showReview) { ReviewComposer(store: store, pr: pr, onApproved: {
            reviewProgress = FileReviewProgress.load()
            expandedReviewed.removeAll(); collapsedDiffs.removeAll()
        }).appAppearance() }
        .sheet(isPresented: $showQuickSearch) {
            QuickPRSearch(store: store, repository: store.localRepository?.name ?? repository) { id in
                selectedPR = id; detailTab = "Diff"; openRequest = UUID()
            }
        }
        .sheet(isPresented: $showURL) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Open a pull request").font(AppTheme.font(21, weight: .semibold))
                Text(store.demo ? "Sample: https://github.com/acme/orbit/pull/142" : "https://github.com/owner/repository/pull/123").font(.caption).foregroundStyle(AppTheme.secondary)
                TextField("GitHub pull request URL", text: $url).frame(width: 440)
                if !urlError.isEmpty { Text(urlError).foregroundStyle(.red) }
                HStack {
                    Button("Cancel") { showURL = false }.keyboardShortcut(.cancelAction)
                    Spacer()
                    Button("Open") {
                        do {
                            let reference = try store.referenceForURL(url)
                            guard store.prepareToOpen(reference) else { return }
                            skipSectionRefresh = section != "All pull requests" || !query.isEmpty
                            section = "All pull requests"; query = ""; selectedPR = reference.id
                            openRequest = UUID(); detailTab = "Diff"; showURL = false; urlError = ""
                        } catch { urlError = error.localizedDescription }
                    }.buttonStyle(AppButtonStyle(primary: true)).keyboardShortcut(.defaultAction).disabled(opening)
                }
            }.padding(24).appAppearance()
        }
    }
    var workspaceActions: WorkspaceActions {
        let enabled = !showQuickSearch && !showFilters && !showURL && !showRepository && !showAccount && !showReview && target == nil && !store.posting && store.replyEditorCount == 0 && store.error == nil
        let paging = enabled && !store.demo && !store.busy && query.trimmingCharacters(in: .whitespacesAndNewlines) == store.activeSearchText && store.filters == store.activeFilters
        return WorkspaceActions(enabled: enabled, refreshEnabled: enabled && !store.demo && !store.busy,
            reviewEnabled: enabled && pr.number > 0 && !pr.files.isEmpty,
            previousPageEnabled: paging && store.page > 1, nextPageEnabled: paging && store.canNextPage,
            search: { focusPane(.search) }, quickSearch: { showQuickSearch = true },
            focusPRs: { focusPane(.pullRequests); if selectedPR == nil { selectedPR = visiblePRs.first?.id } },
            focusFiles: { focusPane(.files); if selectedFile == nil { selectedFile = pr.files.first?.id } },
            diff: { focus = nil; detailTab = "Diff" }, conversations: { focus = nil; detailTab = "Conversations" },
            refresh: refreshWorkspace, openURL: { showURL = true }, openRepository: { showRepository = true },
            previousPR: { movePR(-1) }, nextPR: { movePR(1) }, previousFile: { moveFile(-1) }, nextFile: { moveFile(1) },
            previousPage: { changePage(store.page - 1) }, nextPage: { changePage(store.page + 1) }, finishReview: { showReview = true })
    }
    func openStackPR(_ number: Int, tab: String) {
        let reference = store.stack(pr)?.members.first { $0.number == number }?.pull(repository: pr.repository)
            ?? PullRequest(number: number, repository: pr.repository, title: "Loading pull request…", author: "", requested: false, files: [])
        guard store.prepareToOpen(reference) else { return }
        selectedPR = reference.id; selectedFile = nil; detailTab = tab; openRequest = UUID()
    }
    func movePR(_ direction: Int) {
        focus = .pullRequests
        selectedPR = ListNavigation.destination(in: visiblePRs.map(\.id), selected: selectedPR, direction: direction)
    }
    func moveFile(_ direction: Int) {
        focus = .files; detailTab = "Diff"
        selectedFile = ListNavigation.destination(in: pr.files.map(\.id), selected: selectedFile, direction: direction)
        detailTab = "Diff"
    }
    func refreshWorkspace() {
        Task {
            Task { await store.preloadPRs(store.localRepository?.name ?? repository, force: true) }
            Task { await store.preloadStackPositions(repository: store.localRepository?.name ?? repository, force: true) }
            await store.refresh(section: section, repository: repository, searchText: query, page: store.page, force: true)
            if let selectedPR { await store.select(selectedPR, force: true); await store.loadThreads(pr, force: true) }
        }
    }
    func changePage(_ page: Int) {
        selectedPR = nil
        Task { await store.refresh(section: section, repository: repository, searchText: query, page: page) }
    }
    func diffBody(_ file: ChangedFile, availableWidth: CGFloat) -> some View {
        let threads = (store.threads[pr.id] ?? []).filter { $0.path == file.id }
        let drafts = store.comments.filter { $0.pr == pr.id && $0.account == store.account && $0.file == file.id }
        var anchors = Set(threads.compactMap { store.threadAnchor($0, file: file, pr: pr) })
        for draft in drafts where draft.commit == pr.head {
            if let row = file.lines.first(where: { $0.kind != .header && (draft.side == "LEFT" ? $0.old : $0.new) == draft.line }) { anchors.insert(row.id) }
        }
        let annotations = Dictionary(uniqueKeysWithValues: anchors.map { row in
            (row, AnyView(DiffAnnotationRow(store: store, pr: pr, file: file, row: row, unified: unified).appAppearance()))
        })
        let hasOutside = threads.contains { store.threadAnchor($0, file: file, pr: pr) == nil } || drafts.contains { draft in
            draft.commit != pr.head || !file.lines.contains { $0.kind != .header && (draft.side == "LEFT" ? $0.old : $0.new) == draft.line }
        }
        let revision = threads.map { $0.id + String($0.comments.nodes.count) }.joined(separator: "|") + drafts.map { $0.id.uuidString }.joined(separator: "|")
        return VirtualDiffView(file: file, unified: unified, annotations: annotations,
            outside: hasOutside ? AnyView(VStack(spacing: 0) {
                InlineThreadGroup(store: store, pr: pr, file: file, row: nil)
                InlineDraftGroup(store: store, pr: pr, file: file, row: nil)
            }.appAppearance()) : nil, fileRevision: pr.id + pr.head, revision: revision,
            navigationID: store.commentNavigation.flatMap { $0.pr == pr.id && $0.file == file.id ? $0.id.uuidString : nil } ?? "",
            navigationRow: store.commentNavigation.flatMap { request in
                guard request.pr == pr.id, request.file == file.id, let thread = threads.first(where: { $0.id == request.thread }) else { return nil }
                return store.threadAnchor(thread, file: file, pr: pr) ?? -1
            }, navigationStartRow: store.commentNavigation.flatMap { request in
                guard request.pr == pr.id, request.file == file.id, let thread = threads.first(where: { $0.id == request.thread }) else { return nil }
                if !thread.isOutdated, let start = thread.startLine,
                   let line = file.lines.first(where: { $0.kind != .header && (thread.diffSide == "LEFT" ? $0.old : $0.new) == start }) { return line.id }
                return store.threadAnchor(thread, file: file, pr: pr)
            }) { target = $0 }
            .overlay {
                if file.lines.isEmpty { Text("No patch available. This file may be binary, too large, or not loaded yet.").foregroundStyle(AppTheme.secondary).padding() }
            }
    }
    #if VERIFY
    func legacyDiffBody(_ file: ChangedFile, availableWidth: CGFloat) -> some View {
        // One PR-wide canvas keeps both columns identical when switching files.
        let longest = pr.files.flatMap(\.lines).map { $0.text.utf16.count }.max() ?? 0
        let paneWidth = max(availableWidth / 2, CGFloat(longest) * 7.3 + 110)
        let left = CodeGem.highlighted(file, side: "LEFT")
        let right = CodeGem.highlighted(file, side: "RIGHT")
        return VStack(alignment: .leading, spacing: 0) {
                        if file.lines.isEmpty { Text("No patch available. This file may be binary, too large, or not loaded yet.").foregroundStyle(AppTheme.secondary).padding() }
                        // Retain both view trees, including horizontal scroll and thread state.
                        VStack(spacing: 0) {
                            ScrollView(.horizontal) {
                                VStack(alignment: .leading, spacing: 0) {
                                    ForEach(file.lines) { line in
                                        codeRow(line, file: file, side: line.kind == .removed ? "LEFT" : "RIGHT", highlighted: (line.kind == .removed ? left : right)[line.id], inUnified: true)
                                        InlineThreadGroup(store: store, pr: pr, file: file, row: line.id)
                                        InlineDraftGroup(store: store, pr: pr, file: file, row: line.id)
                                    }
                                }.frame(minWidth: availableWidth)
                            }.opacity(unified ? 1 : 0).frame(height: unified ? nil : 0, alignment: .top).clipped()
                                .allowsHitTesting(unified).accessibilityHidden(!unified)
                            HStack(alignment: .top, spacing: 0) {
                                splitPane(file, side: "LEFT", highlighted: left, viewport: availableWidth / 2, contentWidth: paneWidth)
                                splitPane(file, side: "RIGHT", highlighted: right, viewport: availableWidth / 2, contentWidth: paneWidth)
                            }.opacity(unified ? 0 : 1).frame(height: unified ? 0 : nil, alignment: .top).clipped()
                                .allowsHitTesting(!unified).accessibilityHidden(unified)
                        }
                        InlineThreadGroup(store: store, pr: pr, file: file, row: nil)
                        InlineDraftGroup(store: store, pr: pr, file: file, row: nil)
                    }.frame(minWidth: availableWidth, alignment: .topLeading)
                        .coordinateSpace(name: "diff-" + file.id)
                        .background(CodeGem.background)
    }
    func splitPane(_ file: ChangedFile, side: String, highlighted: [Int: AttributedString], viewport: CGFloat, contentWidth: CGFloat) -> some View {
        ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: 0) {
                Text(side == "LEFT" ? "Original" : "Modified").font(.caption).frame(width: viewport).padding(.vertical, 8)
                ForEach(file.lines) { line in
                    Group {
                        if (side == "LEFT" && line.kind == .added) || (side == "RIGHT" && line.kind == .removed) {
                            Color.clear.frame(height: 28)
                        } else {
                            codeRow(line, file: file, side: side, highlighted: highlighted[line.id])
                        }
                    }.frame(width: contentWidth, alignment: .leading)
                    VStack(spacing: 0) {
                        InlineThreadGroup(store: store, pr: pr, file: file, row: line.id, side: side)
                        InlineDraftGroup(store: store, pr: pr, file: file, row: line.id, side: side)
                    }.frame(width: viewport).fixedSize(horizontal: false, vertical: true)
                        .background(GeometryReader { geometry in
                            Color.clear.preference(key: ThreadHeightKey.self, value: [file.id + "|" + String(line.id) + "|" + side: geometry.size.height])
                        })
                        .frame(height: max(threadHeights[file.id + "|" + String(line.id) + "|LEFT"] ?? 0, threadHeights[file.id + "|" + String(line.id) + "|RIGHT"] ?? 0), alignment: .top)
                }
            }.frame(width: contentWidth, alignment: .leading)
        }.frame(width: viewport).clipped()
    }
    #endif
    func suggestionSource(_ target: CommentTarget) -> String? {
        guard target.side == "RIGHT", let file = pr.files.first(where: { $0.id == target.file }) else { return nil }
        let start = target.startLine ?? target.line
        let lines = file.lines.filter { if let number = $0.new { return (start...target.line).contains(number) }; return false }
        guard lines.count == target.line - start + 1 else { return nil }
        return lines.map(\.text).joined(separator: "\n")
    }
    func codeRow(_ line: DiffLine, file: ChangedFile, side: String, highlighted: AttributedString?, inUnified: Bool = false) -> some View {
        HStack(spacing: 8) {
            Button { target = .init(file: file.id, line: (side == "LEFT" ? line.old : line.new) ?? 1, side: side) } label: {
                Image(systemName: "plus.circle").foregroundStyle(AppTheme.secondary)
            }.buttonStyle(.plain).help("Add inline comment").disabled(line.kind == .header || (side == "LEFT" ? line.old : line.new) == nil)
            Text((side == "LEFT" ? line.old : line.new).map(String.init) ?? "")
                .foregroundStyle(CodeGem.gutter).frame(width: 30, height: 28, alignment: .trailing)
                .contentShape(Rectangle())
                .background(GeometryReader { geometry in
                    Color.clear.preference(key: GutterFrames.self, value: inUnified == unified ? [file.id + "|" + side + "|" + String(line.id): geometry.frame(in: .named("diff-" + file.id))] : [:])
                })
                .help("Drag across rows to comment on a range")
            Text(line.kind == .added ? "+" : line.kind == .removed ? "−" : " ").foregroundStyle(AppTheme.secondary)
            Text(highlighted ?? AttributedString(line.text))
            Spacer(minLength: 12)
        }.font(.system(size: 12, design: .monospaced)).padding(.horizontal, 8).frame(height: 28)
            .background(line.kind == .added ? Color.green.opacity(0.12) : line.kind == .removed ? Color.red.opacity(0.12) : Color.clear)
            .contentShape(Rectangle())
                .highPriorityGesture(DragGesture(minimumDistance: 2, coordinateSpace: .named("diff-" + file.id))
                    .onChanged { value in
                        guard line.kind != .header, (side == "LEFT" ? line.old : line.new) != nil else { return }
                        let prefix = file.id + "|" + side + "|"
                        let nearest = gutterFrames.filter { $0.key.hasPrefix(prefix) }.min { abs($0.value.midY - value.location.y) < abs($1.value.midY - value.location.y) }
                        guard let key = nearest?.key, let row = Int(key.dropFirst(prefix.count)), let range = LineRange.selection(file: file, from: line.id, to: row, side: side) else { dragRange = nil; return }
                        dragFile = file.id; dragSide = side; dragRange = range
                    }
                    .onEnded { _ in
                        if dragFile == file.id, dragSide == side, let range = dragRange {
                            target = CommentTarget(file: file.id, line: range.end, startLine: range.start < range.end ? range.start : nil, side: side)
                        }
                        dragRange = nil; dragFile = ""; dragSide = ""
                    })
            .contextMenu {
                Button("Copy line") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(line.text, forType: .string)
                }
            }
            .overlay {
                if dragFile == file.id, dragSide == side, let range = dragRange, let number = side == "LEFT" ? line.old : line.new, (range.start...range.end).contains(number) {
                    CodeGem.selection.opacity(0.35).allowsHitTesting(false)
                }
            }
    }
}
struct AccountView: View {
    @Bindable var store: ReviewStore
    let openRepository: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var token = ""
    @State private var failure = ""
    @State private var checkingCLI = true
    @State private var cliLogin: String?
    @State private var cliStatus = "Checking GitHub CLI…"
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("GitHub account").font(AppTheme.font(21, weight: .semibold))
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    if checkingCLI { ProgressView().controlSize(.small) }
                    else { Image(systemName: cliLogin == nil ? "terminal" : "checkmark.circle.fill").foregroundStyle(cliLogin == nil ? AppTheme.secondary : AppTheme.success) }
                    Text(cliStatus).font(.headline)
                    Spacer()
                    Button { Task { await checkCLI() } } label: { Image(systemName: "arrow.clockwise") }
                        .help("Check GitHub CLI sign-in again").disabled(checkingCLI)
                }
                if cliLogin != nil {
                    Text("Use your existing GitHub access—no token needed.").font(.callout).foregroundStyle(AppTheme.secondary)
                    Button("Open local repository…", systemImage: "folder") { openRepository(); dismiss() }
                        .disabled(store.busy || store.posting)
                } else if !checkingCLI {
                    Text("In Terminal, run gh auth login --hostname github.com, then check again. Install gh first if needed.").font(.callout).foregroundStyle(AppTheme.secondary).textSelection(.enabled)
                }
            }.padding(14).background(AppTheme.subtle, in: RoundedRectangle(cornerRadius: 8))
            if !store.demo {
                Text(store.localRepository == nil ? "App connected with a token as @\(store.login)" : "App connected through gh as @\(store.login) • \(store.localRepository!.name)")
                    .font(.caption).foregroundStyle(AppTheme.secondary)
            }
            Divider()
            Text("Personal access token (alternative)").font(.headline)
            Text("Select the repository owner and repositories you want to review.").font(.callout)
            VStack(alignment: .leading, spacing: 4) {
                Text("Fine-grained token permissions:").fontWeight(.medium)
                Text("Pull requests: Read and write")
                Text("Contents, Checks, Commit statuses: Read-only")
                Text("Metadata: Read-only (included automatically)")
                Text("Organization Members: Read-only, for team reviewer search")
                Text("Classic token: repo (or public_repo for public repos only); read:org for team search.")
            }.font(.caption).foregroundStyle(AppTheme.secondary)
            Text("Organization policies may require approval or SSO authorization.").font(.caption).foregroundStyle(AppTheme.secondary)
            Link("Create a token on GitHub", destination: URL(string: "https://github.com/settings/personal-access-tokens/new")!)
            SecureField("Personal access token", text: $token).textFieldStyle(.roundedBorder)
            Text("Tokens are stored in macOS Keychain.").font(.caption).foregroundStyle(AppTheme.secondary)
            if !failure.isEmpty { Text(failure).foregroundStyle(.red) }
            HStack {
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction).disabled(store.busy)
                if !store.demo {
                    Button(store.localRepository == nil ? "Sign out" : "Disconnect repository", role: .destructive) {
                        do { try store.disconnect(); dismiss() } catch { Diagnostics.shared.record(error.localizedDescription); failure = error.localizedDescription }
                    }.disabled(store.busy || store.posting)
                }
                Spacer()
                if store.busy { ProgressView().controlSize(.small) }
                Button("Connect token") {
                    Task {
                        do { try await store.connect(token); token = ""; dismiss() }
                        catch { Diagnostics.shared.record(error.localizedDescription); failure = error.localizedDescription }
                    }
                }.buttonStyle(AppButtonStyle(primary: true)).disabled(token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.busy || store.posting)
            }
        }.padding(24).frame(width: 560).appAppearance().interactiveDismissDisabled(store.busy)
            .task { await checkCLI() }
    }
    private func checkCLI() async {
        checkingCLI = true; cliLogin = nil; cliStatus = "Checking GitHub CLI…"
        defer { checkingCLI = false }
        guard let path = try? Commands.ghPath() else { cliStatus = "GitHub CLI isn’t installed"; return }
        do {
            let data = try await Commands.run(path, ["api", "--hostname", "github.com", "user", "--jq", ".login"])
            let login = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !login.isEmpty, login.range(of: #"^[A-Za-z0-9-]+$"#, options: .regularExpression) != nil else { throw GitHubFailure(message: "Invalid CLI user response") }
            guard !Task.isCancelled else { return }
            cliLogin = login; cliStatus = "GitHub CLI signed in as @\(login)"
        } catch {
            guard !Task.isCancelled else { return }
            cliStatus = "Couldn’t verify GitHub CLI sign-in"
        }
    }
}
struct CommentComposer: View {
    let target: CommentTarget
    let demo: Bool
    let suggestion: String?
    let save: (String, Bool) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var bodyText = ""
    @State private var busy = false
    @State private var failure = ""
    @State private var savedAfterFailure = false
    var empty: Bool { bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Add inline comment").font(AppTheme.font(21, weight: .semibold))
            Text("\(target.file) • \(target.side == "LEFT" ? "original" : "modified") line\(target.startLine.map { "s \($0)–" } ?? " ")\(target.line)").font(.caption).foregroundStyle(AppTheme.secondary)
            CommentEditor(text: $bodyText, suggestion: suggestion, codeLanguage: (target.file as NSString).pathExtension, disabled: busy || savedAfterFailure).frame(width: 640)
            if !failure.isEmpty { Text(failure).foregroundStyle(.red).frame(width: 520, alignment: .leading) }
            HStack {
                Button(savedAfterFailure ? "Close" : "Cancel") { dismiss() }.keyboardShortcut(.cancelAction).disabled(busy)
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                Button("Post now") { submit(true) }.disabled(empty || busy || savedAfterFailure)
                Button("Add to review") { submit(false) }.buttonStyle(AppButtonStyle(primary: true)).disabled(empty || busy || savedAfterFailure)
            }
        }.padding(24).appAppearance().interactiveDismissDisabled(busy)
    }
    func submit(_ immediately: Bool) {
        busy = true
        Task {
            defer { busy = false }
            do { try await save(bodyText, immediately); dismiss() }
            catch {
                savedAfterFailure = true
                Diagnostics.shared.record(error.localizedDescription); failure = error.localizedDescription + " Your comment is saved as a local draft. If the result is uncertain, check GitHub before submitting again."
            }
        }
    }
}
struct ReviewComposer: View {
    @Bindable var store: ReviewStore
    let pr: PullRequest
    @Environment(\.dismiss) private var dismiss
    @State private var summary = ""
    var onApproved: () -> Void = {}
    @State private var event = "APPROVE"
    @State private var failure = ""
    var summaryKey: String { "reviewSummary.\(store.account).\(pr.id)" }
    var drafts: [ReviewComment] { store.drafts(pr) }
    var valid: Bool {
        if event == "APPROVE" { return true }
        if event == "REQUEST_CHANGES" { return !summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return !summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !drafts.isEmpty
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Finish review").font(AppTheme.font(21, weight: .semibold))
            Text("\(pr.repository) #\(String(pr.number)) • \(drafts.count) draft comments").foregroundStyle(AppTheme.secondary)
            CommentEditor(text: $summary, suggestion: nil, codeLanguage: "", disabled: store.posting).frame(width: 640)
            AppSegments(title: "Review decision", selection: $event, options: [("Comment", "COMMENT"), ("Approve", "APPROVE"), ("Request changes", "REQUEST_CHANGES")], icons: ["COMMENT": "text.bubble", "APPROVE": "checkmark.circle", "REQUEST_CHANGES": "exclamationmark.bubble"])
                .frame(maxWidth: .infinity).disabled(store.posting)
            if !failure.isEmpty { Text(failure).foregroundStyle(.red).frame(width: 500, alignment: .leading) }
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).disabled(store.posting)
                Spacer()
                if store.posting { ProgressView().controlSize(.small) }
                Button(store.demo ? "Submit demo review" : "Submit review") {
                    Task {
                        do {
                            try await store.send(pr: pr, event: event, summary: summary, selected: drafts)
                            if event == "APPROVE" { onApproved() }
                            summary = ""; dismiss()
                        } catch { Diagnostics.shared.record(error.localizedDescription); failure = error.localizedDescription + " Drafts retained. Check GitHub before retrying an uncertain submission." }
                    }
                }.buttonStyle(AppButtonStyle(primary: true)).disabled(!valid || store.posting)
            }
        }.padding(24).appAppearance().interactiveDismissDisabled(store.posting)
            .onAppear { summary = UserDefaults.standard.string(forKey: summaryKey) ?? "" }
            .onChange(of: summary) { _, value in UserDefaults.standard.set(value, forKey: summaryKey) }
    }
}
