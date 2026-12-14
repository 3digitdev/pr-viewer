import SwiftUI

struct ManagedPRControls: View {
    @Bindable var model: PRManagement
    @Bindable var store: ReviewStore
    let pr: PullRequest
    let refresh: () -> Void
    @State private var showMerge = false
    @State private var method = "squash"
    @State private var showMergeFrom = false
    var prominentMerge = false
    private var writable: Bool { model.info?.permissions?.push == true && model.pull?.state == "open" }
    private var canEdit: Bool { model.pull?.state == "open" && (writable || pr.author.caseInsensitiveCompare(store.login) == .orderedSame) }
    var body: some View {
        HStack(spacing: 10) {
            if prominentMerge { mergeButton }
            else if let pull = model.pull {
                Label(pull.merged ? "Merged" : pull.draft ? "Draft" : pull.state.capitalized, systemImage: pull.draft ? "pencil.circle" : "arrow.triangle.pull")
                    .foregroundStyle(pull.draft ? AppTheme.secondary : AppTheme.success)
                Button(pull.draft ? "Publish PR" : "Convert to draft") {
                    run(pull.draft ? "Publish PR" : "Convert to draft") { try await store.client.setDraft(!pull.draft, pull: pull) }
                }.disabled(!canEdit)
                if let info = model.info {
                    Button("Merge from \(info.default_branch)", systemImage: "arrow.triangle.merge") {
                        showMergeFrom = true
                    }.disabled(!writable || model.loading || model.behind == nil || model.behind == 0 || pull.head.repo?.full_name.lowercased() != pr.repository.lowercased())

                    if let behind = model.behind { Text(behind == 0 ? "Up to date" : "\(behind) commits behind \(info.default_branch)").font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary) }
                }
                Spacer()
                if pull.auto_merge != nil {
                    Label("Auto-merge enabled", systemImage: "clock.arrow.circlepath").foregroundStyle(AppTheme.success)
                    Button("Disable") { run("Disable auto-merge") { try await store.client.setAutoMerge(false, pull: pull, method: method) } }.disabled(!writable)
                }

            } else if model.loading { ProgressView().controlSize(.small); Text("Loading PR controls…").foregroundStyle(AppTheme.secondary) }
            if !prominentMerge && !model.working.isEmpty { ProgressView().controlSize(.small); Text(model.working).font(AppTheme.metadataFont) }
        }.padding(.horizontal, prominentMerge ? 0 : 16).padding(.vertical, prominentMerge ? 0 : 10)
            .disabled(!model.working.isEmpty || store.posting)
            .sheet(isPresented: $showMerge) { mergeSheet }
            .confirmationDialog("Merge from \(model.info?.default_branch ?? "main")?", isPresented: $showMergeFrom) {
                Button("Merge \(model.behind.map(String.init) ?? "unknown number of") commits") {
                    run("Merge from \(model.info?.default_branch ?? "main")") { try await store.client.mergeDefaultIntoPull(repository: pr.repository, number: pr.number) }
                }
            } message: {
                Text("Merge \(model.behind.map { String($0) + " commits" } ?? "commits (count unavailable)") into this PR branch without rebasing. If conflicts occur, the merge is aborted; resolve them in a Git tool that handles conflicts.")
            }
    }
    private var mergeButton: some View {
        Button("Merge…", systemImage: "arrow.triangle.merge") {
            method = model.info?.mergeMethods.contains("squash") == true ? "squash" : (model.info?.mergeMethods.first ?? "merge")
            showMerge = true
        }.buttonStyle(AppButtonStyle(primary: true, large: true))
            .disabled(!writable || model.pull?.draft != false || model.info?.mergeMethods.isEmpty != false)
    }
    private var mergeSheet: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Merge #" + String(pr.number)).font(.title2.bold())
            Text("Merge this PR into \(model.pull?.base.ref ?? pr.base). GitHub’s branch protection rules still apply.")
            Toggle("Squash commits before merging", isOn: Binding(get: { method == "squash" }, set: { method = $0 ? "squash" : (model.info?.mergeMethods.contains("merge") == true ? "merge" : "rebase") }))
                .toggleStyle(.switch).disabled(model.info?.mergeMethods.contains("squash") != true || model.info?.mergeMethods.allSatisfy { $0 == "squash" } == true)
            if method != "squash" { Text("Merge method: " + method.capitalized).font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary) }
            HStack {
                if let state = model.pull?.mergeable_state { Text("Merge status: " + state.replacingOccurrences(of: "_", with: " ")).foregroundStyle(AppTheme.secondary) }
                Spacer()
                Button("Refresh status", systemImage: "arrow.clockwise") { Task { await model.load(pr, client: store.client, force: true) } }.disabled(model.loading)
                if model.loading { ProgressView().controlSize(.small) }
            }
            HStack {
                Button("Close") { showMerge = false }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Merge when ready") {
                    showMerge = false
                    run("Enable auto-merge") { if let pull = model.pull { try await store.client.setAutoMerge(true, pull: pull, method: method) } }
                }
                Button("Merge now") {
                    showMerge = false
                    run("Merge PR") { if let pull = model.pull { try await store.client.mergeManagedPull(repository: pr.repository, pull: pull, method: method) } }
                }.buttonStyle(AppButtonStyle(primary: true)).disabled(model.loading || model.pull?.mergeable != true || ["blocked", "dirty", "draft", "unknown", "behind"].contains(model.pull?.mergeable_state ?? "unknown"))
            }
        }.padding(24).frame(width: 500)
    }
    private func run(_ title: String, action: @escaping () async throws -> Void) {
        Task { if await model.perform(title, pr: pr, store: store, action: action) { refresh() } }
    }
}

struct ManagedSettingsView: View {
    @Bindable var model: PRManagement
    @Bindable var store: ReviewStore
    let pr: PullRequest
    let refresh: () -> Void
    @State private var branch = ""
    @State private var labelSearch = ""
    @State private var confirmBranch = false
    @State private var showBranches = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("Labels").font(.headline)
                    if model.settingsLoading { ProgressView("Loading labels…").controlSize(.small) }
                }
                TextField("Find repository labels…", text: $labelSearch)
                ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), alignment: .leading)], alignment: .leading, spacing: 10) {
                    ForEach(model.labels.filter { labelSearch.isEmpty || $0.name.localizedCaseInsensitiveContains(labelSearch) }) { label in
                        let selected = model.pull?.labels.contains { $0.name == label.name } == true
                        Button {
                            Task {
                                let _ = await model.perform(selected ? "Remove label" : "Add label", pr: pr, store: store) {
                                    try await store.client.setManagedLabel(repository: pr.repository, number: pr.number, label: label.name, selected: !selected)
                                }
                            }
                        } label: {
                            Label(label.name, systemImage: selected ? "checkmark.circle.fill" : "circle").lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }.padding(2)
                }.frame(height: min(220, CGFloat(max(1, model.labels.filter { labelSearch.isEmpty || $0.name.localizedCaseInsensitiveContains(labelSearch) }.count)) * 36))
                Divider()
                Text("Target branch").font(.headline)
                HStack {
                    Button { showBranches.toggle() } label: {
                        HStack { Text(branch.isEmpty ? "Choose branch…" : branch).lineLimit(1); Spacer(); Image(systemName: "chevron.down") }.frame(width: 360)
                    }.popover(isPresented: $showBranches) {
                        ManagedBranchPicker(model: model, selection: $branch, close: { showBranches = false }, refresh: { Task { await model.findBranches("", pr: pr, client: store.client, force: true) } })
                            .task { await model.findBranches("", pr: pr, client: store.client) }
                    }
                    Button("Retarget PR") { confirmBranch = true }.disabled(branch.isEmpty || branch == model.pull?.base.ref)
                }
                Text("Changing the target updates the diff and can invalidate reviews.").font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary)
                Divider()
                Text("Stack").font(.headline)
                if let stack = store.stack(pr), stack.members.count > 1 {
                    Label("\(stack.source) · \(stack.members.count) PRs", systemImage: "square.3.layers.3d")
                    Text(stack.members.map { "#\($0.number)" }.joined(separator: " → ")).textSelection(.enabled)
                } else if model.nativeStack { Label("This PR belongs to a GitHub stack", systemImage: "square.3.layers.3d") }
                else if model.stackCandidates.count > 1 {
                    Text("Compatible branch chain · bottom to top").foregroundStyle(AppTheme.secondary)
                    Text(model.stackCandidates.map { "#\($0)" }.joined(separator: " → ")).textSelection(.enabled)
                    Button("Create GitHub stack", systemImage: "square.3.layers.3d") {
                        Task {
                            if await model.perform("Create stack", pr: pr, store: store, action: {
                                let numbers = try await store.client.branchStack(repository: pr.repository, number: pr.number)
                                guard numbers == model.stackCandidates else { throw GitHubFailure(message: "The branch chain changed. Refresh before creating the stack.") }
                                try await store.client.createManagedStack(repository: pr.repository, numbers: numbers)
                            }) { await model.discoverStack(pr, client: store.client, force: true); refresh() }
                        }
                    }
                } else { Text("No unambiguous branch-linked stack found. Retarget a PR to another PR’s branch to build a chain, then create its GitHub stack here.").foregroundStyle(AppTheme.secondary) }
                HStack {
                    Button("Check stack relationships", systemImage: "arrow.clockwise") { Task { await model.discoverStack(pr, client: store.client, force: true) } }.disabled(model.stackLoading)
                    if model.stackLoading { ProgressView("Checking branches…").controlSize(.small) }
                }
            }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
        }.disabled(!model.working.isEmpty || store.posting || model.pull?.state != "open")
            .task(id: pr.id) {
                await model.load(pr, client: store.client)
                branch = model.pull?.base.ref ?? pr.base
                await model.loadSettings(pr, client: store.client)
                await model.discoverStack(pr, client: store.client)
            }

            .confirmationDialog("Retarget #\(pr.number) to \(branch)?", isPresented: $confirmBranch) {
                Button("Retarget PR") {
                    Task {
                        if await model.perform("Retarget PR", pr: pr, store: store, action: {
                            try await store.client.retargetManagedPull(repository: pr.repository, number: pr.number, branch: branch)
                        }) { refresh() }
                    }
                }
            }
    }
}

struct ManagedBranchPicker: View {
    @Bindable var model: PRManagement
    @Binding var selection: String
    let close: () -> Void
    let refresh: () -> Void
    @State private var search = ""
    private var matches: [String] { model.branches.filter { search.isEmpty || $0.localizedCaseInsensitiveContains(search) } }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TextField("Search all branches…", text: $search)
                Button(action: refresh) { Image(systemName: "arrow.clockwise") }.help("Refresh").disabled(model.branchLoading)
            }
            if !model.branchError.isEmpty { Text(model.branchError).font(AppTheme.metadataFont).foregroundStyle(AppTheme.removed) }
            if model.branchLoading { ProgressView("Loading branches… (\(model.branches.count))").controlSize(.small) }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(matches, id: \.self) { name in
                        Button { selection = name; close() } label: {
                            HStack { Text(name).lineLimit(1).truncationMode(.middle); Spacer(); if selection == name { Image(systemName: "checkmark") } }
                                .padding(8).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain).help(name)
                    }
                }
            }.frame(height: 300).overlay {
                if matches.isEmpty && !model.branchLoading { Text(model.branchError.isEmpty ? "No matching branches" : "Couldn’t load branches. Try Refresh.").foregroundStyle(AppTheme.secondary) }
            }
        }.padding(14).frame(width: 440)
    }
}

struct ManagedCIView: View {
    @Bindable var model: PRManagement
    @Bindable var store: ReviewStore
    let pr: PullRequest
    @State private var expanded: Set<Int> = []
    @State private var expandedJobs: Set<Int> = []
    @State private var copied = ""
    @State private var allChecks = false
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Pipelines").font(.headline)
                if model.awaitingRerun { ProgressView("Waiting for rerun…").controlSize(.small) }
                Text("\(model.runs.filter { $0.conclusion == "success" }.count) passed · \(model.runs.filter(\.failed).count) failed").font(TextAppearance.font(.ci, offset: -1)).foregroundStyle(AppTheme.secondary)
                Spacer()
                Button("Rerun failed") { rerunPipelines(failedOnly: true) }.disabled(model.awaitingRerun || store.posting || !model.working.isEmpty || !model.runs.contains { !$0.pending && $0.failed })
                Button("Rerun all") { rerunPipelines(failedOnly: false) }.disabled(model.awaitingRerun || store.posting || !model.working.isEmpty || !model.runs.contains { !$0.pending })
                Button(allChecks ? "Pipelines" : "All checks") { allChecks.toggle() }
                if model.ciLoading { ProgressView().controlSize(.small) }
                Button("Refresh", systemImage: "arrow.clockwise") { Task { await refreshCI() } }.disabled(model.ciLoading)
                Button("All checks on GitHub", systemImage: "arrow.up.right.square") { open("https://github.com/\(pr.repository)/pull/\(pr.number)/checks") }
            }.padding(14)
            Divider()
            if allChecks { PRCIView(store: store, pr: pr) }
            else { ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(model.runs) { run in pipeline(run) }
                }.padding(16)
            }.overlay {
                if model.runs.isEmpty {
                    if model.ciLoading { ProgressView("Loading pipelines…") }
                    else if model.ciLoaded { ContentUnavailableView("No GitHub Actions runs", systemImage: "checklist", description: Text("Other check providers are available in All checks on GitHub.")) }
                }
            } }
        }.task(id: pr.id + pr.head) {
            await model.load(pr, client: store.client)
            await model.loadCI(pr, client: store.client)
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(20)) } catch { return }
                if model.runs.contains(where: \.pending) || model.awaitingRerun {
                    await refreshCI()
                }
            }
        }
    }
    private func pipeline(_ run: ManagedRun) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    togglePipeline(run)
                } label: { Image(systemName: expanded.contains(run.id) ? "chevron.down" : "chevron.right") }.buttonStyle(.plain).accessibilityLabel("Show pipeline jobs").help(expanded.contains(run.id) ? "Collapse" : "Expand")
                status(run.conclusion ?? run.status)
                Text(run.name ?? "Workflow").fontWeight(.semibold)
                Text("#\(run.run_number) · attempt \(run.run_attempt ?? 1)").font(TextAppearance.font(.ci, offset: -1)).foregroundStyle(AppTheme.secondary)
                Spacer()
                copy(run.html_url)
                Button { open(run.html_url) } label: { Image(systemName: "arrow.up.right.square") }.help("Browser")

            }.padding(12).contentShape(Rectangle()).onTapGesture { togglePipeline(run) }
            if expanded.contains(run.id) {
                if model.jobLoading.contains(run.id) { ProgressView("Loading jobs…").controlSize(.small) }
                ForEach(model.jobs[run.id] ?? []) { job in jobRow(job) }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
            }
        }.background(AppTheme.subtle, in: RoundedRectangle(cornerRadius: 9))
            .disabled(!model.working.isEmpty || store.posting)
    }
    private func jobRow(_ job: ManagedJob) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button {
                    toggleJob(job)
                } label: { Image(systemName: expandedJobs.contains(job.id) ? "chevron.down" : "chevron.right") }.buttonStyle(.plain).accessibilityLabel("Show steps and failure details").help(expandedJobs.contains(job.id) ? "Collapse" : "Expand")
                status(job.conclusion ?? job.status)
                if let url = job.html_url { copy(url); Button { open(url) } label: { Image(systemName: "arrow.up.right.square") }.help("Browser") }
                Text(job.name)
                Spacer()
                if job.status == "completed" { Button("Rerun") { rerun(job: job.id) }.disabled(model.awaitingRerun) }
            }.padding(.vertical, 4).contentShape(Rectangle()).onTapGesture { toggleJob(job) }
            if expandedJobs.contains(job.id) {
                if let message = model.jobDetailsNotice[job.id] { Text(message).font(TextAppearance.font(.ci, offset: -1)).foregroundStyle(AppTheme.secondary).padding(.leading, 24) }
                CIJobLogDetails(jobID: job.id, suppliedJob: job, store: store, pr: pr)
                ForEach(Array((model.annotations[job.id] ?? []).enumerated()), id: \.offset) { _, annotation in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(annotation.path):\(annotation.start_line) · \(annotation.annotation_level)").font(TextAppearance.font(.ci, offset: -1)).foregroundStyle(AppTheme.secondary)
                        if let title = annotation.title { Text(title).bold() }
                        Text(annotation.message).textSelection(.enabled)
                    }.padding(10).frame(maxWidth: .infinity, alignment: .leading).background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 6))
                }
            }
        }.padding(.leading, 20).padding(.vertical, 4)
    }
    private func togglePipeline(_ run: ManagedRun) {
        if !expanded.insert(run.id).inserted { expanded.remove(run.id) }
        else { Task { await model.loadJobs(run.id, pr: pr, client: store.client) } }
    }
    private func toggleJob(_ job: ManagedJob) {
        if !expandedJobs.insert(job.id).inserted { expandedJobs.remove(job.id) }
        else { Task { await model.loadAnnotations(job, pr: pr, client: store.client) } }
    }
    private func status(_ value: String) -> some View {
        let success = value == "success", failed = ["failure", "timed_out", "action_required"].contains(value)
        return Label(value.replacingOccurrences(of: "_", with: " ").capitalized, systemImage: success ? "checkmark.circle.fill" : failed ? "xmark.circle.fill" : "clock")
            .font(TextAppearance.font(.ci, offset: -1)).foregroundStyle(success ? AppTheme.success : failed ? AppTheme.removed : AppTheme.secondary)
    }
    private func copy(_ url: String) -> some View {
        Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(url, forType: .string); copied = url } label: { Image(systemName: copied == url ? "checkmark" : "link") }.help("Copy")
    }
    private func open(_ value: String) { if let url = URL(string: value) { _ = BrowserLinks.open(url) } }
    private func refreshCI() async {
        store.jobLogs.clear()
        await model.loadCI(pr, client: store.client, force: true)
        for run in expanded {
            await model.loadJobs(run, pr: pr, client: store.client)
            for job in model.jobs[run] ?? [] where expandedJobs.contains(job.id) { await model.loadAnnotations(job, pr: pr, client: store.client) }
        }
    }
    private func rerunPipelines(failedOnly: Bool) {
        let runs = model.runs.filter { !$0.pending && (!failedOnly || $0.failed) }
        Task {
            if await model.perform("Rerun pipelines", pr: pr, store: store, action: {
                for run in runs { try await store.client.rerunManagedCI(repository: pr.repository, run: run.id, failedOnly: failedOnly) }
            }) {
                model.ciRefreshUntil = Date().addingTimeInterval(90)
                model.notice = "Rerun requested. Waiting for GitHub to report the new attempt."
                await refreshCI()
            }
        }
    }
    private func rerun(run: Int? = nil, job: Int? = nil, failedOnly: Bool = false) {
        Task {
            if await model.perform("Rerun CI", pr: pr, store: store, action: {
                try await store.client.rerunManagedCI(repository: pr.repository, run: run, job: job, failedOnly: failedOnly)
            }) {
                model.ciRefreshUntil = Date().addingTimeInterval(90)
                model.notice = "Rerun requested. Waiting for GitHub to report the new attempt."
                await refreshCI()
            }
        }
    }
}
