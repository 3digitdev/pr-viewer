import SwiftUI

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
    @State private var commandHeld = false
    @State private var history = ViewHistory<WorkspaceVisit>()
    @State private var restoringHistory = false
    @State private var location: WorkspaceLocation = .review
    private var activeView: WorkspaceView {
        get { location.view }
        nonmutating set { location = newValue == .review ? .review : .myPRList }
    }
    private var myPRDetail: Bool { location == .myPRDetail }
    @State private var myPRDirectory = MyPRDirectory()
    @State private var myPRRefresh = UUID()
    @State private var management = PRManagement()
    private var canOpenIncomingLink: Bool {
        workspaceReady && !store.posting && !showReview && !showQuickSearch && !showURL && !showFilters && !showAccount && !showRepository && target == nil && store.replyEditorCount == 0
    }
    private func openIncomingLink() {
        guard canOpenIncomingLink, let url = incomingLink.pending else { return }
        incomingLink.pending = nil
        do {
            let reference = try store.referenceForURL(url.absoluteString)
            guard store.prepareToOpen(reference) else { return }
            activeView = .review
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
    @AppStorage("diffHideComments") private var hideComments = false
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
    @State private var fileQuery = ""
    @State private var excludedFileExtensions: Set<String> = []
    @State private var collapsedFolders: Set<String> = []
    @State private var threadHeights: [String: CGFloat] = [:]
    @State private var collapsedDiffs: Set<String> = []
    @State private var expandedReviewed: Set<String> = []
    @State private var reviewProgress = FileReviewProgress.load()
    private var filteredFilePaths: [String] {
        FileTreeFilter.paths(pr.files.map(\.id), query: fileQuery, excludedExtensions: excludedFileExtensions)
    }
    private var visibleFileEntries: [FileTreeEntry] {
        FileTreeEntry.rows(paths: filteredFilePaths, collapsed: fileQuery.isEmpty ? collapsedFolders : [])
    }
    private var fileFilterControls: some View {
        HStack(spacing: 8) {
            TextField("Filter files…", text: $fileQuery).textFieldStyle(AppTextFieldStyle())
                .accessibilityLabel("Filter files by path")
            Menu {
                let counts = Dictionary(grouping: pr.files.map(\.id), by: FileTreeFilter.fileExtension)
                ForEach(counts.keys.sorted(), id: \.self) { ext in
                    Button {
                        if !excludedFileExtensions.insert(ext).inserted { excludedFileExtensions.remove(ext) }
                    } label: {
                        Label("\(ext.isEmpty ? "No extension" : "." + ext) (\(counts[ext]?.count ?? 0))", systemImage: excludedFileExtensions.contains(ext) ? "circle" : "checkmark")
                    }
                }
                if !excludedFileExtensions.isEmpty {
                    Divider()
                    Button("Show all extensions") { excludedFileExtensions = [] }
                }
            } label: {
                Image(systemName: "line.3.horizontal.decrease.circle" + (excludedFileExtensions.isEmpty ? "" : ".fill"))
            }.menuStyle(.borderlessButton).fixedSize().accessibilityLabel("Filter file extensions").help("Extensions")
        }.disabled(isLoadingPR || pr.number == 0)
    }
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
            .buttonStyle(.plain).foregroundStyle(AppTheme.secondary).help(title.hasPrefix("Hide") ? "Collapse" : "Expand").accessibilityLabel(title)
    }
    private func collapsedPane(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            paneButton(title, icon: icon, action: action).padding(.top, 12)
            Spacer(minLength: 0)
        }.frame(width: 32).frame(maxHeight: .infinity).background(AppTheme.surface)
    }
    private func focusPane(_ target: FocusTarget) {
        if target != .files || !myPRDetail { activeView = .review }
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
            if activeView == .review {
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
                    } label: { Image(systemName: "xmark.circle") }
                    .accessibilityLabel("Clear filters").help("Clear")
                    .disabled(store.demo || store.posting || (store.filters.isDefault && store.activeFilterSetID == nil))
                    Button { refreshWorkspace() } label: {
                        ZStack {
                            Image(systemName: "arrow.counterclockwise").opacity(store.busy ? 0 : 1)
                            if store.busy { ProgressView().controlSize(.mini).scaleEffect(0.8) }
                        }.frame(width: 14, height: 14)
                    }.accessibilityLabel("Refresh PR list").help("Refresh")
                        .disabled(store.demo || store.busy || store.posting)
                }
                if !store.demo && store.hasSearchResults {
                    HStack {
                        Button { changePage(store.page - 1) } label: { Image(systemName: "chevron.left") }.help("Previous").disabled(store.page <= 1 || store.busy || store.posting || (query.trimmingCharacters(in: .whitespacesAndNewlines) != store.activeSearchText || store.filters != store.activeFilters))
                        Spacer()
                        Text(store.pageLabel).font(AppTheme.metadataFont).monospacedDigit()
                        Spacer()
                        Button { changePage(store.page + 1) } label: { Image(systemName: "chevron.right") }.help("Next").disabled(!store.canNextPage || store.busy || store.posting || (query.trimmingCharacters(in: .whitespacesAndNewlines) != store.activeSearchText || store.filters != store.activeFilters))
                    }
                    if store.totalResults > 1000 { Text("Only the first 1,000 matches are browsable. Narrow your search for more.").font(AppTheme.smallMetadataFont).foregroundStyle(AppTheme.secondary) }
                }
                ScrollViewReader { proxy in
                List(visiblePRs) { item in
                    Button { selectedPR = item.id } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.title).font(TextAppearance.font(.pullRequests, weight: .medium))
                        Text("\(item.repository) #\(String(item.number))").font(TextAppearance.font(.pullRequests, offset: -1)).foregroundStyle(AppTheme.secondary)
                        Text("by \(store.authorLabel(item.author))").font(TextAppearance.font(.pullRequests, offset: -2)).foregroundStyle(AppTheme.secondary)
                        PRMetrics(pr: item, stack: store.stackPosition(item), textFont: TextAppearance.font(.pullRequests, offset: -1))
                    }.padding(8).frame(maxWidth: .infinity, alignment: .leading)
                        .foregroundStyle(AppTheme.text)
                        .background(selectedPR == item.id ? AppTheme.selected : .clear, in: RoundedRectangle(cornerRadius: 8))
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain).id(item.id).help(item.title)
                        .listRowBackground(Color.clear)
                        .accessibilityAddTraits(selectedPR == item.id ? .isSelected : [])
                }.listStyle(.sidebar).scrollContentBackground(.hidden).background(AppTheme.surface).focusable(!visiblePRs.isEmpty).focused($focus, equals: .pullRequests)
                    .onChange(of: selectedPR) { _, id in if let id { proxy.scrollTo(id) } }
                    .onAppear { if let selectedPR { proxy.scrollTo(selectedPR) } }
                }
                if !store.demo && !store.busy && visiblePRs.isEmpty { Text(store.hasSearchResults ? "No matching pull requests" : "No PRs loaded. Refresh or open a PR.").font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary) }
            }.padding().background(AppTheme.surface)
                .frame(width: sidebarSize)
            } else {
                collapsedPane("Show PR sidebar", icon: "sidebar.left") { sidebarCollapsed = false }
            }
            WorkspacePaneDivider(width: Binding(get: { sidebarSize }, set: { sidebarWidth = $0 }), maximum: max(200, geometry.size.width - (treeCollapsed ? 32 : treeSize) - 500), enabled: !sidebarCollapsed)
            }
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
                    fileFilterControls
                }.padding()
                Divider()
                ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                    let commentCounts = fileCommentCounts
                    if filteredFilePaths.isEmpty && !pr.files.isEmpty {
                        Text("No matching files").foregroundStyle(AppTheme.secondary).frame(maxWidth: .infinity).padding(.vertical, 24)
                    }
                    ForEach(visibleFileEntries) { entry in
                        HStack(spacing: 6) {
                            if entry.folder {
                                Button {
                                    if !collapsedFolders.insert(entry.id).inserted { collapsedFolders.remove(entry.id) }
                                } label: {
                                    HStack(spacing: 4) {
                                        FolderStateIcon(open: !collapsedFolders.contains(entry.id))
                                        Text(entry.name).font(TextAppearance.font(.tree, offset: -1)).foregroundStyle(AppTheme.folder).lineLimit(1).help(entry.id)
                                    }.contentShape(Rectangle())
                                }.buttonStyle(.plain).accessibilityLabel("Toggle folder " + entry.id)
                            } else {
                                Image(systemName: isReviewed(entry.id) ? "checkmark.circle.fill" : "doc.text")
                                    .foregroundStyle(isReviewed(entry.id) ? AppTheme.success : AppTheme.secondary)
                                Text(entry.name).lineLimit(1).help(entry.id)
                                Spacer(minLength: 0)
                                if let count = commentCounts[entry.id], count > 0 {
                                    HStack(spacing: 3) {
                                        Image(systemName: "text.bubble").font(.system(size: 10))
                                        Text(String(count)).font(TextAppearance.font(.tree)).monospacedDigit()
                                    }.foregroundStyle(AppTheme.secondary)
                                        .help("\(count) comment\(count == 1 ? "" : "s"), including replies and local drafts")
                                        .accessibilityElement(children: .ignore)
                                        .accessibilityLabel("\(count) comments")
                                }
                                if let changed = pr.files.first(where: { $0.id == entry.id }) {
                                    LineChanges(additions: changed.addedLines, deletions: changed.removedLines).font(TextAppearance.font(.tree))
                                }
                                Button { markReviewed(entry.id, !isReviewed(entry.id)) } label: {
                                    ReviewEyeIcon(closed: isReviewed(entry.id))
                                        .foregroundStyle(isReviewed(entry.id) ? AppTheme.success : AppTheme.secondary)
                                }.buttonStyle(.plain).frame(width: 22, height: 24).contentShape(Rectangle())
                                    .help(isReviewed(entry.id) ? "Unreview" : "Review")
                                    .accessibilityLabel((isReviewed(entry.id) ? "Mark unreviewed " : "Mark reviewed ") + entry.id)
                            }
                        }.font(TextAppearance.font(.tree))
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
                            .id(entry.id)
                    }
                    }.padding(.horizontal, 8)
                }.background(AppTheme.surface).focusable(!pr.files.isEmpty).focusEffectDisabled().focused($focus, equals: .files)
                    .onKeyPress(.downArrow) { moveFile(1); return .handled }
                    .onKeyPress(.upArrow) { moveFile(-1); return .handled }
                    .onChange(of: store.commentNavigation?.id) { _, _ in
                        if let request = store.commentNavigation, request.pr == pr.id { hideComments = false; diagramPreview = false; rawMarkdownFiles.insert(request.file); selectedFile = request.file; detailTab = "Diff"; collapsedDiffs.remove(request.file); expandedReviewed.insert(request.file) }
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
                if activeView == .mine {
                    HStack {
                        Button("My PRs", systemImage: "chevron.left") {
                            guard store.transitionDetail(to: nil) else { return }
                            selectedPR = nil; location = .myPRList; myPRRefresh = UUID(); management.reset("")
                        }.disabled(store.posting)
                        Button("Refresh PR", systemImage: "arrow.clockwise") { refreshManagedPR() }.disabled(store.posting || isLoadingPR)
                        Spacer()
                    }.padding(.horizontal, 16).padding(.top, 10)
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(pr.state.capitalized, systemImage: "arrow.triangle.pull").foregroundStyle(AppTheme.success).font(AppTheme.font(15, weight: .medium))
                        Text("\(pr.repository) #\(String(pr.number))").foregroundStyle(AppTheme.secondary).font(AppTheme.font(15, weight: .medium))
                        if let label = PRReviewDecision.label(store.reviewDecisions[store.stackKey(pr)]) {
                            let approved = store.reviewDecisions[store.stackKey(pr)] == "APPROVED"
                            Label(label, systemImage: approved ? "checkmark.circle.fill" : "exclamationmark.bubble.fill")
                                .font(AppTheme.font(12, weight: .medium))
                                .foregroundStyle(approved ? AppTheme.success : AppTheme.removed)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background((approved ? AppTheme.success : AppTheme.removed).opacity(0.12), in: Capsule())
                        }
                        Spacer()
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString("https://github.com/\(pr.repository)/pull/\(pr.number)", forType: .string)
                            copiedPR = pr.id
                            Task { try? await Task.sleep(for: .seconds(2)); if copiedPR == pr.id { copiedPR = "" } }
                        } label: { Label(copiedPR == pr.id ? "Copied" : "Copy Link", systemImage: copiedPR == pr.id ? "checkmark" : "link") }
                            .buttonStyle(AppButtonStyle(large: true)).foregroundStyle(AppTheme.secondary).accessibilityLabel("Copy pull request link")
                        Button {
                            if let url = URL(string: "https://github.com/\(pr.repository)/pull/\(pr.number)") { _ = BrowserLinks.open(url) }
                        } label: { Label("GitHub", systemImage: "arrow.up.right.square") }
                        .buttonStyle(AppButtonStyle(large: true)).help("Browser").accessibilityLabel("Open pull request on GitHub in browser").disabled(pr.number == 0)
                        if let status = store.myReviewLabel(pr) { Label(status, systemImage: store.myReview(pr) == "APPROVED" ? "checkmark.circle.fill" : "text.bubble").foregroundStyle(store.myReview(pr) == "APPROVED" ? AppTheme.success : AppTheme.secondary) }
if activeView == .mine {
                            ManagedPRControls(model: management, store: store, pr: pr, refresh: refreshManagedPR, prominentMerge: true)
                        }
if activeView == .review {
                        Button(store.myReviewLabel(pr) != nil && store.drafts(pr).isEmpty ? "Review again" : "Finish review (\(store.drafts(pr).count))") { showReview = true }.buttonStyle(AppButtonStyle(primary: true, large: true)).disabled(pr.number == 0 || pr.files.isEmpty || store.posting)
                        }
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
                        Text(pr.number == 0 ? "Open a PR URL or select a pull request from the sidebar." : "\(store.authorLabel(pr.author)) → \(pr.base)" ).font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary)
                        PRMetrics(pr: pr, stack: store.stackPosition(pr))
                    }
                }.padding(.horizontal, 16).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading).background(AppTheme.surface)
                if activeView == .mine {
                    ManagedPRControls(model: management, store: store, pr: pr, refresh: refreshManagedPR)
                    if !management.error.isEmpty || !management.notice.isEmpty {
                        HStack {
                            Image(systemName: management.error.isEmpty ? "checkmark.circle" : "exclamationmark.triangle")
                            Text(management.error.isEmpty ? management.notice : management.error).textSelection(.enabled)
                            Spacer()
                            Button { management.error = ""; management.notice = "" } label: { Image(systemName: "xmark") }.buttonStyle(.plain).help("Dismiss")
                        }.font(AppTheme.metadataFont).foregroundStyle(management.error.isEmpty ? AppTheme.secondary : AppTheme.removed).padding(.horizontal, 16).padding(.bottom, 10)
                    }
                }
                Divider()
                HStack(spacing: 12) {
                    AppSegments(title: "PR detail", selection: $detailTab, options: [("Diff", "Diff"), ("Description", "Description"), ("Conversations", "Conversations"), ("CI", "CI")] + ((store.stack(pr)?.members.count ?? 0) > 1 ? [("Stack", "Stack")] : []) + (activeView == .mine ? [("Manage", "Manage")] : [])).frame(maxWidth: activeView == .mine ? 640 : ((store.stack(pr)?.members.count ?? 0) > 1 ? 540 : 450))
                    Spacer(minLength: 0)
                    if detailTab == "Diff" {
                        Toggle("Hide comments", isOn: $hideComments).toggleStyle(.checkbox).font(AppTheme.metadataFont).fixedSize()
                        AppSegments(title: "Diff view", selection: $unified, options: [("Split", false), ("Unified", true)]).frame(width: 180)
                    }
                }.padding(.horizontal, 12).padding(.vertical, 8)
                if isLoadingPR {
                    ProgressView("Loading PR…").controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if detailTab == "Description" {
                    PRDescriptionView(client: store.client, pr: pr)
                } else if detailTab == "Stack" {
                    StackView(store: store, pr: pr) { number, tab in openStackPR(number, tab: tab) }.font(TextAppearance.font(.stack))
                } else if detailTab == "Manage", activeView == .mine {
                    ManagedSettingsView(model: management, store: store, pr: pr, refresh: refreshManagedPR)
                } else if detailTab == "CI" {
                    if activeView == .mine { ManagedCIView(model: management, store: store, pr: pr).font(TextAppearance.font(.ci)) }
                    else { PRCIView(store: store, pr: pr).font(TextAppearance.font(.ci)) }
                } else if detailTab == "Conversations" {
                    ConversationsView(store: store, pr: pr, selectedFile: selectedFile) { path in selectedFile = path; collapsedDiffs.remove(path); expandedReviewed.insert(path); detailTab = "Diff" }
                } else {
                if !hideComments && store.loadingThreads.contains(pr.id) {
                    ProgressView("Loading conversations…").controlSize(.small).padding(8)
                }
                if !hideComments, let failure = store.threadErrors[pr.id] {
                    HStack {
                        Text(failure).font(AppTheme.metadataFont).foregroundStyle(.red)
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
                                    LineChanges(additions: file.addedLines, deletions: file.removedLines).font(AppTheme.metadataFont)
                                    Spacer()
                                    if MarkdownFilePreview.supports(file.id) {
                                        AppSegments(title: "Markdown display", selection: Binding(get: { !rawMarkdownFiles.contains(file.id) }, set: { if $0 { rawMarkdownFiles.remove(file.id) } else { rawMarkdownFiles.insert(file.id) } }), options: [("Rendered", true), ("Raw", false)]).frame(width: 170)
                                    } else if !MermaidDocument.diagrams(source: file.newSource, path: file.id).isEmpty || !MermaidDocument.diagrams(source: file.oldSource, path: file.id).isEmpty {
                                        Button(diagramPreview ? "Raw diff" : "Preview") { diagramPreview.toggle() }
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
                                        if activeView == .mine {
                                            Button("Manage PR") { detailTab = "Manage" }.buttonStyle(AppButtonStyle(primary: true, large: true))
                                        } else {
                                        Button(store.myReviewLabel(pr) != nil && store.drafts(pr).isEmpty ? "Review again" : "Finish review (\(store.drafts(pr).count))") { showReview = true }
                                            .buttonStyle(AppButtonStyle(primary: true, large: true))
                                            .disabled(pr.number == 0 || store.posting)
                                        }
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
    private var workspaceContent: some View {
        HStack(spacing: 0) {
        ViewsNavigation(selection: Binding(get: { activeView }, set: { switchWorkspace($0) }), commandHeld: commandHeld).disabled(store.posting || store.busy)
        if location.showsDetail {
        VStack(spacing: 0) {
        workspaceColumns
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        Divider()
        DiagnosticStatusBar(activity: store.activity).fixedSize(horizontal: false, vertical: true).background(AppTheme.surface)
        }
        } else {
        MyPRsView(store: store, repository: store.localRepository?.name ?? repository, refreshToken: myPRRefresh,
            open: { member, tab in
                let reference = member.pull(repository: store.localRepository?.name ?? repository)
                guard store.prepareToOpen(reference) else { return }
                selectedPR = reference.id; selectedFile = nil; detailTab = tab; openRequest = UUID()
                management.reset(reference.id); location = .myPRDetail
            }, account: { showAccount = true }, directory: myPRDirectory)
        }
        }
    }
    private var workspaceObservers: some View {
        workspaceContent
        .onPreferenceChange(ThreadHeightKey.self) { threadHeights = $0 }
        .onPreferenceChange(GutterFrames.self) { gutterFrames = $0 }
        .toolbar(removing: .sidebarToggle)
        .focusedSceneValue(\.workspaceActions, workspaceActions)
        .background(HistoryArrowShortcuts(actions: workspaceActions, commandHeld: $commandHeld).frame(width: 0, height: 0))
        .task(id: historyVisit) {
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled, workspaceReady else { return }
            if restoringHistory { restoringHistory = false; return }
            history.record(historyVisit)
        }
        .onChange(of: workspaceReady) { _, ready in if ready { history.record(historyVisit) } }
        .onChange(of: pr.files.map(\.id)) { _, ids in
            if selectedFile == nil || !ids.contains(selectedFile ?? "") { selectedFile = ids.first }
        }
        .onChange(of: store.connectionID) { _, _ in
            history.clear(); restoringHistory = false
            selectedPR = nil; management.reset(""); myPRDirectory.reset()
            if activeView == .mine { location = .myPRList }
        }
        .onChange(of: store.detailEpoch) { _, _ in management.reset(pr.id) }
        .onChange(of: incomingLink.pending) { _, _ in openIncomingLink() }
        .onChange(of: canOpenIncomingLink) { _, ready in if ready { openIncomingLink() } }
        .onChange(of: target != nil || showReview || store.replyEditorCount > 0, initial: true) { _, editing in
            AppUpdateSafety.editorOpen = editing
        }
    }
    private var workspaceTasks: some View {
        workspaceObservers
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
        .task(id: "repository-caches|\(store.connectionID)|\(store.localRepository?.name ?? repository)|\(store.demo)") {
            management.branchDirectory = store.repositoryBranches
            guard !store.demo else { return }
            let repo = store.localRepository?.name ?? repository
            store.configureRepositoryRefresh(repo)
            await store.repositoryRefresh.refreshDue()
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(60)) } catch { return }
                await store.repositoryRefresh.refreshDue()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            guard !store.demo else { return }
            Task { await store.repositoryRefresh.refreshDue() }
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)) { _ in
            guard !store.demo else { return }
            Task { await store.repositoryRefresh.refreshDue() }
        }
        .task(id: "review-status|\(store.detailEpoch)|\(pr.id)|\(pr.head)") {
            async let mine: () = store.loadMyReview(pr)
            async let decision: () = store.loadReviewDecision(pr)
            _ = await (mine, decision)
        }
        .task(id: "management|\(store.detailEpoch)|\(activeView.rawValue)|\(pr.id)|\(pr.head)|\(isLoadingPR)") {
            if activeView == .mine, myPRDetail, !isLoadingPR { await management.load(pr, client: store.client, force: true) }
            else if management.key != pr.id { management.reset(pr.id) }
        }
        .onChange(of: pr.id) { _, _ in
            management.reset(pr.id)
            if !restoringHistory && detailTab == "Stack" && store.stack(pr) == nil { detailTab = "Diff" }
        }
        .onChange(of: store.localReviewVersion) { _, _ in reviewProgress = FileReviewProgress.load() }
        .onChange(of: reviewKey) { _, _ in fileQuery = ""; excludedFileExtensions = []; rawMarkdownFiles = []; collapsedDiffs = []; expandedReviewed = []; collapsedFolders = [] }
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
    }
    var body: some View {
        workspaceTasks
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
            CommentComposer(target: target, demo: store.demo, suggestion: suggestionSource(target), indentationSize: AppPreferences.shared.value.indentation(for: pr.files.first { $0.id == target.file })) { body, posted in
                try await store.add(body, target: target, pr: pr, immediately: posted)
            }.appAppearance()
        }
        .sheet(isPresented: $showReview) { ReviewComposer(store: store, pr: pr, onApproved: {
            reviewProgress = FileReviewProgress.load()
            expandedReviewed.removeAll(); collapsedDiffs.removeAll()
        }).appAppearance() }
        .sheet(isPresented: $showQuickSearch) {
            QuickPRSearch(store: store, repository: store.localRepository?.name ?? repository) { id in
                activeView = .review
                selectedPR = id; detailTab = "Diff"; openRequest = UUID()
            }
        }
        .sheet(isPresented: $showURL) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Open a pull request").font(AppTheme.font(21, weight: .semibold))
                Text(store.demo ? "Sample: https://github.com/acme/orbit/pull/142" : "https://github.com/owner/repository/pull/123").font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary)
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
                            openRequest = UUID(); detailTab = "Diff"; activeView = .review; showURL = false; urlError = ""
                        } catch { urlError = error.localizedDescription }
                    }.buttonStyle(AppButtonStyle(primary: true)).keyboardShortcut(.defaultAction).disabled(opening)
                }
            }.padding(24).appAppearance()
        }
    }
    private var historyVisit: WorkspaceVisit {
        WorkspaceVisit(location: location, repository: store.localRepository?.name ?? repository,
                       prID: location.showsDetail ? selectedPR : nil,
                       tab: location.showsDetail ? detailTab : "Diff", author: myPRDirectory.selectedAuthor)
    }
    private func navigateHistory(_ direction: Int) {
        guard let visit = history.destination(direction) else { return }
        if let id = visit.prID, visit.location.showsDetail {
            let parts = id.split(separator: "#")
            guard parts.count == 2, let number = Int(parts[1]) else { return }
            let reference = PullRequest(number: number, repository: String(parts[0]), title: "Loading pull request…", author: "", requested: false, files: [])
            guard store.prepareToOpen(reference) else { return }
            selectedPR = id; selectedFile = nil; openRequest = UUID()
        } else {
            guard store.transitionDetail(to: nil) else { return }
            selectedPR = nil
        }
        restoringHistory = true
        history.move(direction)
        if repository != visit.repository { skipSectionRefresh = true }
        repository = visit.repository
        myPRDirectory.selectAuthor(visit.author ?? store.login, current: store.login)
        location = visit.location; detailTab = visit.tab; management.reset(visit.prID ?? "")
    }
    private func switchWorkspace(_ destination: WorkspaceView) {
        guard destination != activeView, !store.posting, !store.busy else { return }
        if destination == .mine {
            guard store.transitionDetail(to: nil) else { return }
            selectedPR = nil; location = .myPRList; management.reset("")
        }
        if destination == .review && detailTab == "Manage" { detailTab = "Diff" }
        activeView = destination
    }
    var workspaceActions: WorkspaceActions {
        let enabled = !showQuickSearch && !showFilters && !showURL && !showRepository && !showAccount && !showReview && target == nil && !store.posting && store.replyEditorCount == 0 && store.error == nil
        let paging = enabled && activeView == .review && !store.demo && !store.busy && query.trimmingCharacters(in: .whitespacesAndNewlines) == store.activeSearchText && store.filters == store.activeFilters
        return WorkspaceActions(backEnabled: enabled && history.destination(-1) != nil, forwardEnabled: enabled && history.destination(1) != nil, back: { navigateHistory(-1) }, forward: { navigateHistory(1) }, enabled: enabled, switchViewEnabled: enabled && !store.busy, showReviewView: { switchWorkspace(.review) }, showMyPRsView: { switchWorkspace(.mine) }, refreshEnabled: enabled && !store.demo && !store.busy,
            reviewEnabled: enabled && activeView == .review && pr.number > 0 && !pr.files.isEmpty,
            previousPageEnabled: paging && store.page > 1, nextPageEnabled: paging && store.canNextPage,
            search: { focusPane(.search) }, quickSearch: { showQuickSearch = true },
            focusPRs: { focusPane(.pullRequests); if selectedPR == nil { selectedPR = visiblePRs.first?.id } },
            focusFiles: { focusPane(.files); if selectedFile == nil { selectedFile = pr.files.first?.id } },
            diff: { focus = nil; detailTab = "Diff" }, conversations: { focus = nil; detailTab = "Conversations" },
            refresh: { if activeView == .mine { if myPRDetail { refreshManagedPR() } else { myPRRefresh = UUID() } } else { refreshWorkspace() } }, openURL: { showURL = true }, openRepository: { showRepository = true },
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
        activeView = .review
        focus = .pullRequests
        selectedPR = ListNavigation.destination(in: visiblePRs.map(\.id), selected: selectedPR, direction: direction)
    }
    func moveFile(_ direction: Int) {
        focus = .files; detailTab = "Diff"
        guard let path = ListNavigation.destination(in: visibleFileEntries.filter { !$0.folder }.map(\.id), selected: selectedFile, direction: direction) else { return }
        selectedFile = path
        collapsedDiffs.remove(path)
        expandedReviewed.insert(path)
    }
    func refreshManagedPR() {
        Task {
            guard let id = selectedPR else { return }
            store.stackCache.removeAll(); store.ciCache.removeAll(); management.stackLoaded = false
            await store.select(id, force: true)
            guard selectedPR == id else { return }
            await management.load(pr, client: store.client, force: true)
            await store.loadThreads(pr, force: true)
            myPRRefresh = UUID()
        }
    }
    func refreshWorkspace() {
        Task {
            store.configureRepositoryRefresh(store.localRepository?.name ?? repository)
            Task { await store.repositoryRefresh.refreshDue(force: true) }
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
        return VirtualDiffView(textStyle: AppPreferences.shared.value.style(.diff), indentationSize: AppPreferences.shared.value.indentation(for: file), file: file, unified: unified, annotations: hideComments ? [:] : annotations,
            outside: !hideComments && hasOutside ? AnyView(VStack(spacing: 0) {
                InlineThreadGroup(store: store, pr: pr, file: file, row: nil)
                InlineDraftGroup(store: store, pr: pr, file: file, row: nil)
            }.appAppearance()) : nil, fileRevision: pr.id + pr.head, revision: revision + "|hideComments=\(hideComments)",
            navigationID: store.commentNavigation.flatMap { $0.pr == pr.id && $0.file == file.id ? $0.id.uuidString : nil } ?? "",
            navigationRow: store.commentNavigation.flatMap { request in
                guard request.pr == pr.id, request.file == file.id, let thread = threads.first(where: { $0.id == request.thread }) else { return nil }
                return store.threadAnchor(thread, file: file, pr: pr) ?? -1
            }, navigationStartRow: store.commentNavigation.flatMap { request in
                guard request.pr == pr.id, request.file == file.id, let thread = threads.first(where: { $0.id == request.thread }) else { return nil }
                if !thread.isOutdated, let start = thread.startLine,
                   let line = file.lines.first(where: { $0.kind != .header && (thread.diffSide == "LEFT" ? $0.old : $0.new) == start }) { return line.id }
                return store.threadAnchor(thread, file: file, pr: pr)
            }) { hideComments = false; target = $0 }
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
                Text(side == "LEFT" ? "Original" : "Modified").font(AppTheme.metadataFont).frame(width: viewport).padding(.vertical, 8)
                ForEach(file.lines) { line in
                    Group {
                        if (side == "LEFT" && line.kind == .added) || (side == "RIGHT" && line.kind == .removed) {
                            Color.clear.frame(height: 22)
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
            }.buttonStyle(.plain).help("Comment").disabled(line.kind == .header || (side == "LEFT" ? line.old : line.new) == nil)
            Text((side == "LEFT" ? line.old : line.new).map(String.init) ?? "")
                .foregroundStyle(CodeGem.gutter).frame(width: 30, height: 22, alignment: .trailing)
                .contentShape(Rectangle())
                .background(GeometryReader { geometry in
                    Color.clear.preference(key: GutterFrames.self, value: inUnified == unified ? [file.id + "|" + side + "|" + String(line.id): geometry.frame(in: .named("diff-" + file.id))] : [:])
                })

            Text(line.kind == .added ? "+" : line.kind == .removed ? "−" : " ").foregroundStyle(AppTheme.secondary)
            Text(highlighted ?? AttributedString(line.text))
            Spacer(minLength: 12)
        }.font(.system(size: 12, design: .monospaced)).padding(.horizontal, 8).frame(height: 22)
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
                        .help("Refresh").accessibilityLabel("Check GitHub CLI sign-in")
                        .disabled(checkingCLI)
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
                    .font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary)
            }
            Divider()
            Text("Personal access token (alternative)").font(.headline)
            Text("Select the repository owner and repositories you want to review.").font(.callout)
            VStack(alignment: .leading, spacing: 4) {
                Text("Fine-grained token permissions:").fontWeight(.medium)
                Text("Pull requests: Read and write")
                Text("Contents, Checks, Commit statuses, Actions: Read-only for viewing")
                Text("My PRs management: Contents and Actions: Read and write; Issues: Read and write for labels")
                Text("Metadata: Read-only (included automatically)")
                Text("Organization Members: Read-only, for team reviewer search")
                Text("Classic token: repo (or public_repo for public repos only); read:org for team search.")
            }.font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary)
            Text("Organization policies may require approval or SSO authorization.").font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary)
            Link("Create a token on GitHub", destination: URL(string: "https://github.com/settings/personal-access-tokens/new")!)
            SecureField("Personal access token", text: $token).textFieldStyle(.roundedBorder)
            Text("Tokens are stored in macOS Keychain.").font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary)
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
    var indentationSize: Int? = nil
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
            Text("\(target.file) • \(target.side == "LEFT" ? "original" : "modified") line\(target.startLine.map { "s \($0)–" } ?? " ")\(target.line)").font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary)
            CommentEditor(text: $bodyText, suggestion: suggestion, codeLanguage: (target.file as NSString).pathExtension, disabled: busy || savedAfterFailure, indentationSize: indentationSize).frame(width: 640)
            if !failure.isEmpty { Text(failure).foregroundStyle(.red).frame(width: 520, alignment: .leading) }
            HStack {
                Button(savedAfterFailure ? "Close" : "Cancel") { dismiss() }.keyboardShortcut(.cancelAction).disabled(busy)
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                let immediately = AppPreferences.shared.value.commentImmediately
                Button(immediately ? "Add to Review" : "Comment Now") { submit(!immediately) }.disabled(empty || busy || savedAfterFailure)
                Button(immediately ? "Comment Now" : "Add to Review") { submit(immediately) }.buttonStyle(AppButtonStyle(primary: true)).formSubmitShortcut().disabled(empty || busy || savedAfterFailure)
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
    @State private var event = AppPreferences.shared.value.validReviewDecision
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
                }.buttonStyle(AppButtonStyle(primary: true)).formSubmitShortcut().disabled(!valid || store.posting)
            }
        }.padding(24).appAppearance().interactiveDismissDisabled(store.posting)
            .onAppear { summary = UserDefaults.standard.string(forKey: summaryKey) ?? "" }
            .onChange(of: summary) { _, value in UserDefaults.standard.set(value, forKey: summaryKey) }
    }
}
