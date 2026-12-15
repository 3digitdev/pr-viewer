import SwiftUI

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
    let jobLogs = CIJobLogs()
    let stackPreloader = StackPRPreloader()
    let repositoryRefresh = RepositoryRefreshCoordinator()
    let repositoryBranches = RepositoryBranches()
    private(set) var connectionID = UUID()
    var detailEpoch = UUID()
    var activeDetailID: String?
    var localReviewVersion = 0
    private var recentPRs: [String: (pr: PullRequest, loadedAt: Date)] = [:]
    private var threadsLoadedAt: [String: Date] = [:]
    var reviewDecisions: [String: String] = [:]
    var myReviews: [String: String] = [:]
    var myReviewDates: [String: Date] = [:]
    var stackCommentCache: [String: (comments: [StackIssueComment], loadedAt: Date)] = [:]
    private func recentPR(_ reference: PullRequest) -> PullRequest? {
        if let cached = recentPRs[account + "|" + reference.id], Date().timeIntervalSince(cached.loadedAt) < 60 { return cached.pr }
        return stackPreloader.cached(reference)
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
    var stackDirectoryRequests: [String: UUID] = [:]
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
    private var quickPRRequest = UUID()
    func preloadPRs(_ repository: String, force: Bool = false) async {
        guard !demo else { return }
        let scope = account.lowercased() + ":" + repository.lowercased()
        guard force || quickPRScope != scope else { return }
        let request = UUID(); quickPRRequest = request
        quickPRScope = scope; quickPRLoading = true; quickPRError = nil
        let key = "quickPRs.v1." + scope
        quickPRs = (UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([CachedPR].self, from: $0) }) ?? []
        quickPRVersion += 1
        let version = generation
        do {
            let items = try await client.openPRMetadata(repository: repository)
            guard generation == version && quickPRScope == scope && quickPRRequest == request else { return }
            quickPRs = items
            if let data = try? JSONEncoder().encode(quickPRs) { UserDefaults.standard.set(data, forKey: key) }
            quickPRVersion += 1
        } catch { if generation == version && quickPRScope == scope && quickPRRequest == request { quickPRError = error.localizedDescription } }
        if generation == version && quickPRScope == scope && quickPRRequest == request { quickPRLoading = false }
    }
    var directoryEntries: [ReviewerSuggestion] = [] {
        didSet {
            authorNames = directoryEntries.reduce(into: [:]) { names, entry in
                guard !entry.login.contains("/"), let name = entry.name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return }
                names[entry.login.lowercased()] = name
            }
            quickPRVersion += 1
        }
    }
    private(set) var authorNames: [String: String] = [:]
    func authorLabel(_ login: String) -> String {
        guard let name = authorNames[login.lowercased()] else { return "@" + login }
        return name + " (@" + login + ")"
    }
    var directoryLoading = false
    var directoryWarning: String?
    private var directoryScope = ""
    private var directoryRequest = UUID()
    func preloadDirectory(_ repository: String, force: Bool = false) async {
        guard !demo else { return }
        let scope = account.lowercased() + ":" + repository.lowercased()
        if directoryScope == scope && !force { return }
        let request = UUID(); directoryRequest = request
        directoryScope = scope; directoryLoading = true; directoryWarning = nil
        let key = "peopleDirectory.v1." + scope
        if let data = UserDefaults.standard.data(forKey: key), let saved = try? JSONDecoder().decode(DirectorySnapshot.self, from: data) { directoryEntries = saved.people + saved.teams }
        else { directoryEntries = [] }
        let version = generation, api = client
        var people = directoryEntries.filter { !$0.login.contains("/") }, teams = directoryEntries.filter { $0.login.contains("/") }
        do { people = try await api.allPeople(repository: repository) }
        catch { if directoryScope == scope && directoryRequest == request { directoryWarning = "People refresh failed: " + error.localizedDescription } }
        guard version == generation && directoryScope == scope && directoryRequest == request else { return }
        directoryEntries = people + teams
        do { teams = try await api.allTeams(owner: repository.components(separatedBy: "/")[0]) }
        catch { if directoryScope == scope && directoryRequest == request { directoryWarning = "Team refresh failed: " + error.localizedDescription } }
        guard version == generation && directoryScope == scope && directoryRequest == request else { return }
        directoryEntries = people + teams; directoryLoading = false
        if let data = try? JSONEncoder().encode(DirectorySnapshot(people: people, teams: teams)) { UserDefaults.standard.set(data, forKey: key) }
    }
    private var filterScope = ""
    func restoreFilters(repository: String) {
        let name = localRepository?.name ?? repository
        let scope = account.lowercased() + ":" + name.lowercased()
        guard filterScope != scope else { return }
        filterScope = scope
        SettingsRepository.shared.account = account; SettingsRepository.shared.repository = name
        let defaults = DefaultFilterPreferences().resolve(account: account, repository: name)
        filters = defaults.0; activeFilterSetID = defaults.1
        if automaticallyPreloadDirectory { warmRepositoryCaches(name) }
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
    let automaticallyPreloadDirectory: Bool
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
    func ownsDetail(_ id: String) -> Bool { activeDetailID == id }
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
        stackPreloader.retarget(next)
        clearDetailData()
        activeDetailID = next
        if let next, let reference = stackPreloader.reference(next) { restorePreloadedStack(reference) }
        return true
    }
    private func clearDetailData() {
        jobLogs.clear()
        detailEpoch = UUID()
        for task in ciRequests.values { task.cancel() }
        ciRequests.removeAll(); ciCache.removeAll()
        preparedPRFiles.removeAll(); recentPRs.removeAll(); inlineAnchors.removeAll()
        threads.removeAll(); threadsLoadedAt.removeAll(); threadErrors.removeAll(); loadingThreads.removeAll()
        stackCache.removeAll(); stackErrors.removeAll(); loadingStacks.removeAll(); stackCommentCache.removeAll()
        reviewDecisions.removeAll(); myReviews.removeAll(); myReviewDates.removeAll()
        loadingPRs.removeAll(); commentNavigation = nil; threadExpansion.removeAll()
        openedPR = nil
        // Search metadata remains available; full PR contents do not.
        if !demo { for index in pulls.indices { pulls[index].files = []; pulls[index].descriptionText = nil } }
        filteredLists.removeAll()
        comments.removeAll { $0.posted }
        URLCache.shared.removeAllCachedResponses()
        if stackPreloader.allowed.isEmpty { CodeGem.clearCache() }
        else { CodeGem.retainCache(for: stackPreloader.files) }
    }
    // A new connection must not inherit data or in-flight results from the old account.
    func resetConnectionState() {
        stackPreloader.clear()
        repositoryRefresh.clear()
        repositoryBranches.clear()
        generation += 1; connectionID = UUID(); activeDetailID = nil
        clearDetailData()
        SettingsRepository.shared.account = ""; SettingsRepository.shared.repository = ""
        listRequest = UUID(); filterScope = ""; directoryScope = ""; quickPRScope = ""
        directoryRequest = UUID(); quickPRRequest = UUID(); stackDirectoryRequests.removeAll()
        directoryEntries = []; directoryLoading = false; directoryWarning = nil
        quickPRs = []; quickPRLoading = false; quickPRError = nil; quickPRVersion += 1
        stackPositions.removeAll(); stackDirectoryScopes.removeAll(); filteredLists.removeAll()
        filters = PRFilters(); activeFilters = PRFilters(); activeFilterSetID = nil
        hasSearchResults = false; page = 1; totalResults = 0; estimatedTotal = false
    }
    func validateActiveAccount() async throws {
        guard !demo else { throw GitHubFailure(message: "Connect to GitHub before changing a PR.") }
        // A CLI session can change independently of the app. Tokens are fixed for a connection.
        if localRepository != nil {
            let expected = connectionID, login = self.login
            let current: APIUser = try await client.request("/user")
            guard expected == connectionID, current.login.caseInsensitiveCompare(login) == .orderedSame else {
                throw GitHubFailure(message: "The active GitHub account changed. Reconnect before making changes.")
            }
        }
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
        resetConnectionState()
        token = ""; localRepository = repository; login = user.login; demo = false; pulls = []; repositories = [repository.name]
        PRLinkScope.remember(repository.name)
        UserDefaults.standard.set(repository.path, forKey: "localRepositoryPath")
        activity = "Connected to \(repository.name) through GitHub CLI."
        if automaticallyPreloadDirectory { warmRepositoryCaches(repository.name) }
    }
    func connect(_ value: String) async throws {
        guard !busy && !posting else { return }
        busy = true; defer { busy = false }
        let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let api = GitHubClient(token: clean)
        let user: APIUser = try await api.request("/user")
        try TokenVault.write(clean)
        UserDefaults.standard.removeObject(forKey: "localRepositoryPath"); localRepository = nil
        resetConnectionState()
        token = clean; login = user.login; demo = false; pulls = []; repositories = []
        activity = "Signed in as \(user.login). Refresh or open a PR URL."
    }
    func disconnect() throws {
        guard !busy && !posting else { return }
        if localRepository == nil { try TokenVault.delete() }
        UserDefaults.standard.removeObject(forKey: "localRepositoryPath"); localRepository = nil
        resetConnectionState()
        token = ""; login = ""; demo = true; pulls = fixtures; repositories = ["acme/orbit", "acme/compass"]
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
    func load(_ reference: PullRequest, background: Bool = false) async throws -> PullRequest {
        let epoch = detailEpoch
        let request = UUID()
        let connection = connectionID
        if !background { loadingPRs[reference.id] = request }
        defer { if !background && loadingPRs[reference.id] == request { loadingPRs.removeValue(forKey: reference.id) } }
        func valid() -> Bool { connectionID == connection && !Task.isCancelled && (background || (epoch == detailEpoch && loadingPRs[reference.id] == request)) }

        let started = Date()
        let api = client
        async let detail: APIPull = api.request("/repos/\(reference.repository)/pulls/\(reference.number)")
        async let changed: [APIFile] = api.all("/repos/\(reference.repository)/pulls/\(reference.number)/files")
        let (pull, files) = try await (detail, changed)
        guard valid() else { throw CancellationError() }
        // Discover the stack alongside file preparation, but keep the PR loading
        // until both complete so navigation never appears after the diff is ready.
        let stackReference = PullRequest(number: pull.number, repository: reference.repository, title: pull.title, author: pull.user.login, requested: reference.requested, files: [], head: pull.head.sha, base: pull.base.ref, state: pull.state, descriptionText: pull.body)
        @Sendable func discoverStack() async { if !background { await loadStack(stackReference) } }
        async let stack: () = discoverStack()
        let metadataTime = Date().timeIntervalSince(started)
        let preparedKey = account + "|" + reference.id + "|" + pull.head.sha + "|" + pull.base.sha
        if let cached = preparedPRFiles[preparedKey] {
            await stack
            guard valid() else { throw CancellationError() }
            Diagnostics.shared.record("PERF PR \(reference.id): prepared cache hit, \(Int(metadataTime * 1000)) ms", level: "PERF")
            return PullRequest(number: pull.number, repository: reference.repository, title: pull.title, author: pull.user.login, requested: reference.requested, files: cached, head: pull.head.sha, base: pull.base.ref, state: pull.state, descriptionText: pull.body, additions: pull.additions, deletions: pull.deletions, createdAt: pull.created_at, closedAt: pull.closed_at)
        }
        // GitHub PR patches compare the merge base, not necessarily the base branch tip.
        let comparison: APIComparison? = try? await api.request("/repos/\(reference.repository)/compare/\(pull.base.sha)...\(pull.head.sha)")
        guard valid() else { throw CancellationError() }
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
            while next < min(background ? 1 : 4, files.count) { enqueue(next); next += 1 }
            var result: [(Int, ChangedFile, Bool)] = []
            while let item = await group.next() {
                if Task.isCancelled { group.cancelAll(); break }
                result.append(item)
                if next < files.count { enqueue(next); next += 1 }
            }
            return result.sorted { $0.0 < $1.0 }
        }
        let changedFiles = loaded.map { $0.1 }
        // Warm every file before publishing the PR, so tree navigation does no parsing.
        for file in changedFiles {
            guard valid() else { throw CancellationError() }
            await CodeGem.warm(file, side: "LEFT", priority: background ? .utility : .userInitiated)
            await CodeGem.warm(file, side: "RIGHT", priority: background ? .utility : .userInitiated)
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
        guard valid() else { throw CancellationError() }
        let newBytes = size(changedFiles)
        if !background {
            if preparedPRFiles.count >= 8 || preparedPRFiles.values.reduce(0, { $0 + size($1) }) + newBytes > 64_000_000 { preparedPRFiles.removeAll() }
            if newBytes <= 64_000_000 { preparedPRFiles[preparedKey] = changedFiles }
        }
        Diagnostics.shared.record("PERF PR \(reference.id): metadata \(Int(metadataTime * 1000)) ms, total prepared \(Int(Date().timeIntervalSince(started) * 1000)) ms, \(changedFiles.count) files", level: "PERF")
        return PullRequest(number: pull.number, repository: reference.repository, title: pull.title, author: pull.user.login, requested: reference.requested,
            files: changedFiles, head: pull.head.sha, base: pull.base.ref, state: pull.state, descriptionText: pull.body, additions: pull.additions, deletions: pull.deletions, createdAt: pull.created_at, closedAt: pull.closed_at)
    }
    // Publish the cached reference before fetching, so search can dismiss immediately.
    @discardableResult func prepareToOpen(_ reference: PullRequest) -> Bool {
        guard transitionDetail(to: reference.id) else { return false }
        if !demo { PRLinkScope.remember(reference.repository) }
        openedPR = recentPR(reference) ?? reference
        if stackPreloader.cached(reference) != nil { Diagnostics.shared.record("PERF stack cache hit \(reference.id)", level: "PERF") }
        if !demo && recentPR(reference) == nil { loadingPRs[reference.id] = UUID() }
        return true
    }
    func select(_ id: String, force: Bool = false) async {
        guard !demo else { return }
        if force { stackPreloader.clear() }
        if !force && openedPR?.id == id && loadingPRs[id] == nil && recentPR(openedPR!) != nil { return }
        guard let ref = (openedPR?.id == id ? openedPR : nil) ?? pulls.first(where: { $0.id == id }) else { return }
        let version = generation, epoch = detailEpoch
        do {
            let loaded: PullRequest
            if !force, let cached = recentPR(ref) { loaded = cached }
            else {
                if !force, let pending = stackPreloader.pending(id) {
                    Diagnostics.shared.record("PERF stack preload promoted \(id)", level: "PERF")
                    let marker = loadingPRs[id]
                    do { loaded = try await pending.value; guard loadingPRs[id] == marker else { return } }
                    catch { guard epoch == detailEpoch, !Task.isCancelled, loadingPRs[id] == marker else { return }; loaded = try await load(ref) }
                } else { loaded = try await load(ref) }
                guard version == generation, epoch == detailEpoch else { return }
                if recentPRs.count >= 8 { recentPRs.removeAll() }
                recentPRs[account + "|" + id] = (loaded, Date())
            }
            guard version == generation, epoch == detailEpoch else { return }
            loadingPRs.removeValue(forKey: id)
            PRLinkScope.remember(loaded.repository)
            restorePreloadedStack(loaded)
            if let snapshot = stack(loaded) { preloadStack(loaded, snapshot: snapshot, loaded: true) }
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
        if event != "IMMEDIATE" { await loadReviewDecision(pr) }
    }
}

