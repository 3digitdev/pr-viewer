import SwiftUI

struct APICheckPage: Decodable, Sendable {
    let total_count: Int
    let check_runs: [APICheckRun]
}
struct APICheckRun: Decodable, Sendable {
    struct App: Decodable, Sendable { let name: String; let slug: String? }
    struct Output: Decodable, Sendable { let title: String?; let summary: String?; let text: String? }
    let id: Int
    let name: String
    let status: String
    let conclusion: String?
    let html_url: String?
    let details_url: String?
    let started_at: String?
    let completed_at: String?
    let app: App?
    let output: Output?
}
struct APICommitStatus: Decodable, Sendable {
    let id: Int
    let context: String
    let state: String
    let description: String?
    let target_url: String?
    let updated_at: String?
}
struct CICheck: Identifiable, Sendable {
    let id: String
    let name: String
    let provider: String
    let status: String
    let summary: String
    let details: String
    let url: String?
    let updated: String?
    var failed: Bool { ["failure", "error", "timed_out", "action_required", "startup_failure", "stale"].contains(status) }
    var pending: Bool { ["queued", "in_progress", "waiting", "pending", "requested"].contains(status) }
    var passed: Bool { status == "success" }
    var label: String { status.replacingOccurrences(of: "_", with: " ").capitalized }
    var icon: String { failed ? "xmark.circle.fill" : pending ? "clock" : passed ? "checkmark.circle.fill" : "minus.circle" }
    var color: Color { failed ? .red : pending ? .orange : passed ? AppTheme.success : AppTheme.secondary }
    static func statuses(_ source: [APICommitStatus]) -> [Self] {
        var seen = Set<String>()
        return source.sorted { ($0.updated_at ?? "") > ($1.updated_at ?? "") }.filter { seen.insert($0.context).inserted }.map {
            Self(id: "status-\($0.id)", name: $0.context, provider: "Commit status", status: $0.state, summary: $0.description ?? "", details: "", url: $0.target_url, updated: $0.updated_at)
        }
    }
    static func run(_ run: APICheckRun) -> Self {
        Self(id: "check-\(run.id)", name: run.name, provider: run.app?.name ?? "Check run", status: run.conclusion ?? run.status,
             summary: [run.output?.title, run.output?.summary].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n\n"),
             details: run.output?.text ?? "", url: run.html_url ?? run.details_url, updated: run.completed_at ?? run.started_at)
    }
}
extension GitHubClient {
    func checkRuns(repository: String, head: String) async throws -> [CICheck] {
        let runs: [APICheckRun] = try await pages { page in
            let result: APICheckPage = try await request("/repos/\(repository)/commits/\(head)/check-runs?filter=latest&per_page=100&page=\(page)")
            return GitHubPage(items: result.check_runs, total: result.total_count)
        }
        return runs.map(CICheck.run)
    }
}
struct PRDescriptionView: View {
    let client: GitHubClient
    let pr: PullRequest
    var body: some View {
        GeometryReader { geometry in
            if let description = pr.descriptionText, !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                SelectableDescription(source: description, client: client)
            } else {
                Text("No description provided").foregroundStyle(AppTheme.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

struct PRCIView: View {
    @Bindable var store: ReviewStore
    let pr: PullRequest
    @State private var checks: [CICheck] = []
    @State private var loading = false
    @State private var warning = ""
    @State private var requestID = UUID()
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("CI status").font(TextAppearance.font(.ci, offset: 4, weight: .semibold))
                Text("\(checks.filter(\.passed).count) passed · \(checks.filter(\.failed).count) failed · \(checks.filter(\.pending).count) pending")
                    .font(TextAppearance.font(.ci, offset: -1)).foregroundStyle(AppTheme.secondary)
                Spacer()
                if loading { ProgressView().controlSize(.small) }
                Button("Refresh") { Task { await load(force: true) } }.disabled(loading)
                Link("Open on GitHub", destination: URL(string: "https://github.com/\(pr.repository)/pull/\(pr.number)/checks")!)
                    .buttonStyle(AppButtonStyle())
            }.padding(16)
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if !warning.isEmpty { Text(warning).foregroundStyle(.orange).font(TextAppearance.font(.ci, offset: -1)) }
                    ForEach(checks) { check in
                        CICheckRow(check: check, store: store, pr: pr)
                    }
                }.padding(16)
            }.overlay {
                if checks.isEmpty {
                    if loading { ProgressView("Loading CI…") }
                    else { Text("No CI checks reported for this commit").foregroundStyle(AppTheme.secondary) }
                }
            }
        }.background(AppTheme.surface)
            .task(id: pr.id + pr.head) {
                checks = []; warning = ""
                await load()
                while !Task.isCancelled && checks.contains(where: \.pending) {
                    do { try await Task.sleep(for: .seconds(20)) } catch { return }
                    await load()
                }
            }
    }
    private func load(force: Bool = false) async {
        if force { store.jobLogs.clear() }
        guard pr.number > 0, pr.head != "demo" else { return }
        let token = UUID(); requestID = token
        if let cached = store.ciCache[store.ciKey(pr)] { checks = cached.checks; warning = cached.warning }
        loading = true
        defer { if requestID == token { loading = false } }
        let snapshot = await store.loadCI(pr, force: force)
        guard requestID == token, !Task.isCancelled else { return }
        checks = snapshot.checks; warning = snapshot.warning; loading = false
    }

}

private struct CICheckRow: View {
    let check: CICheck
    @Bindable var store: ReviewStore
    let pr: PullRequest
    private var jobID: Int? { CIJobLogs.jobID(check.url, repository: pr.repository) }
    @State private var expanded = false
    private var hasDetails: Bool { jobID != nil || !check.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !check.details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                if hasDetails {
                    Button { expanded.toggle() } label: { Image(systemName: expanded ? "chevron.down" : "chevron.right").font(TextAppearance.font(.ci, offset: -1)) }
                        .buttonStyle(.plain).accessibilityLabel(expanded ? "Collapse details" : "Expand details").help(expanded ? "Collapse" : "Expand")
                }
                Image(systemName: check.icon).foregroundStyle(check.color)
                Text(check.name).fontWeight(.medium)
                Spacer()
                Text(check.label).font(TextAppearance.font(.ci, offset: -1)).foregroundStyle(check.color)
                if let address = check.url, let url = URL(string: address), ["https", "http"].contains(url.scheme ?? "") {
                    Link("Open ↗", destination: url).buttonStyle(AppButtonStyle())
                        .help(check.provider == "GitHub Actions" ? "Open in GitHub Actions" : "Open check details")
                }
            }.padding(.horizontal, 12).padding(.vertical, 6)
                .contentShape(Rectangle())
                .onTapGesture { if hasDetails { expanded.toggle() } }
            if hasDetails && expanded {
                VStack(alignment: .leading, spacing: 10) {
                    if let jobID { CIJobLogDetails(jobID: jobID, store: store, pr: pr) }
                    if !check.summary.isEmpty { MarkdownComment(check.summary) }
                    if !check.details.isEmpty { MarkdownComment(check.details) }
                }.padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 10)
            }
        }
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(AppTheme.divider, lineWidth: 0.75))
    }
}

struct CISnapshot: Sendable {
    let checks: [CICheck]
    let warning: String
    let loadedAt: Date
    func isFresh(at now: Date = Date()) -> Bool {
        now.timeIntervalSince(loadedAt) < (checks.contains(where: \.pending) || !warning.isEmpty ? 20 : 300)
    }
}
extension ReviewStore {
    nonisolated static func captureCI(_ operation: @Sendable () async throws -> [CICheck]) async -> Result<[CICheck], Error> {
        do { return .success(try await operation()) } catch { return .failure(error) }
    }
    func ciKey(_ pr: PullRequest) -> String { account.lowercased() + "|" + pr.repository.lowercased() + "|" + pr.head }
    func loadCI(_ pr: PullRequest, force: Bool = false) async -> CISnapshot {
        let key = ciKey(pr), epoch = detailEpoch
        if !force, let cached = ciCache[key], cached.isFresh() { return cached }
        if let pending = ciRequests[key] { return await pending.value }
        let api = client
        let request = Task { @MainActor in
            var found: [CICheck] = [], errors: [String] = []
            async let runs = Self.captureCI { try await api.checkRuns(repository: pr.repository, head: pr.head) }
            async let statuses = Self.captureCI {
                let values: [APICommitStatus] = try await api.all("/repos/\(pr.repository)/commits/\(pr.head)/statuses")
                return CICheck.statuses(values)
            }
            let (runResult, statusResult) = await (runs, statuses)
            for (label, result) in [("Check runs", runResult), ("Commit statuses", statusResult)] {
                switch result {
                case .success(let checks): found += checks
                case .failure(let error): errors.append(label + ": " + error.localizedDescription)
                }
            }
            found.sort {
                let a = $0.failed ? 0 : $0.pending ? 1 : 2, b = $1.failed ? 0 : $1.pending ? 1 : 2
                return a == b ? $0.name.localizedStandardCompare($1.name) == .orderedAscending : a < b
            }
            for error in errors { Diagnostics.shared.record(error) }
            let snapshot = CISnapshot(checks: found, warning: errors.joined(separator: "\n"), loadedAt: Date())
            if self.detailEpoch == epoch && !Task.isCancelled { self.ciCache[key] = snapshot; self.ciRequests[key] = nil }
            return snapshot
        }
        ciRequests[key] = request
        return await request.value
    }
}
