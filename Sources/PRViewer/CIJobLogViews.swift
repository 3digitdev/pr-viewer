import SwiftUI

struct CIJobLogDetails: View {
    let jobID: Int
    var suppliedJob: ManagedJob? = nil
    @Bindable var store: ReviewStore
    let pr: PullRequest
    @State private var state = CIJobLogs.Entry()
    @State private var expanded: Set<Int> = []
    @State private var allOutput = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if state.metadataLoading { ProgressView("Loading job steps…").controlSize(.small) }
            if !state.error.isEmpty { Text(state.error).foregroundStyle(AppTheme.removed) }
            if let job = state.job {
                ForEach(job.steps ?? []) { step in
                    VStack(alignment: .leading, spacing: 5) {
                        Button { toggle(step) } label: {
                            HStack(spacing: 8) {
                                Image(systemName: expanded.contains(step.number) ? "chevron.down" : "chevron.right")
                                Image(systemName: step.conclusion == "success" ? "checkmark.circle.fill" : step.conclusion == "failure" ? "xmark.circle.fill" : "clock")
                                    .foregroundStyle(step.conclusion == "success" ? AppTheme.success : step.conclusion == "failure" ? AppTheme.removed : AppTheme.secondary)
                                Text(step.name).fontWeight(step.conclusion == "failure" ? .semibold : .regular)
                                Spacer()
                                Text((step.conclusion ?? step.status).replacingOccurrences(of: "_", with: " ").capitalized).foregroundStyle(AppTheme.secondary)
                            }.padding(.vertical, 6).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        if expanded.contains(step.number) {
                            if let document = state.document {
                                let lines = document.output(for: step)
                                if !lines.isEmpty {
                                    CILogConsole(lines: lines, truncated: document.truncated)
                                        .help("GitHub step times have second precision; adjacent output may overlap. All job output includes the complete context.")
                                } else {
                                    Text("No timestamped output for this step. Use All job output to inspect the complete log.").foregroundStyle(AppTheme.secondary).padding(8)
                                }
                            } else if !state.loading && state.logError.isEmpty {
                                Text("No log output loaded.").foregroundStyle(AppTheme.secondary)
                            }
                        }
                    }
                }
                HStack {
                    Button(allOutput ? "Hide all job output" : "All job output", systemImage: "terminal") {
                        allOutput.toggle()
                        if allOutput { loadLogs() }
                    }
                    if state.loading { ProgressView("Loading logs…").controlSize(.small) }
                    Spacer()
                    if let url = job.html_url, let address = URL(string: url) {
                        Button("Full logs on GitHub", systemImage: "arrow.up.right.square") { _ = BrowserLinks.open(address) }
                    }
                }
                if !state.logError.isEmpty {
                    HStack {
                        Text(state.logError).foregroundStyle(AppTheme.secondary)
                        Button("Retry") { loadLogs() }.disabled(state.loading)
                    }
                }
                if allOutput, let document = state.document { CILogConsole(lines: document.lines, truncated: document.truncated) }
            }
        }.font(TextAppearance.font(.ci, offset: -1))
            .task(id: "\(pr.id)|\(jobID)|\(store.jobLogs.revision)") {
                guard store.ownsDetail(pr.id) else { return }
                state = store.jobLogs.entry(jobID)
                await store.jobLogs.prepare(jobID, supplied: suppliedJob, repository: pr.repository, client: store.client)
                guard !Task.isCancelled, store.ownsDetail(pr.id) else { return }
                expanded.formUnion((state.job?.steps ?? []).filter { $0.conclusion == "failure" }.map(\.number))
                if !expanded.isEmpty || allOutput { await store.jobLogs.load(jobID, repository: pr.repository, client: store.client) }
            }
    }
    private func toggle(_ step: ManagedJob.Step) {
        if !expanded.insert(step.number).inserted { expanded.remove(step.number) }
        else { loadLogs() }
    }
    private func loadLogs() {
        Task {
            guard store.ownsDetail(pr.id) else { return }
            await store.jobLogs.load(jobID, repository: pr.repository, client: store.client)
        }
    }
}

private struct CILogConsole: View {
    let lines: [CILogDocument.Line]
    let truncated: Bool
    @State private var groups: Set<Int> = []
    @State private var search = ""
    @State private var copied = false
    private var rows: [(line: CILogDocument.Line, depth: Int)] { CILogDocument.visible(lines, expanded: groups, search: search) }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Output").fontWeight(.medium)
                TextField("Find in output…", text: $search).frame(maxWidth: 240)
                Spacer()
                Button(copied ? "Copied" : "Copy output", systemImage: copied ? "checkmark" : "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(lines.map(\.display).joined(separator: "\n"), forType: .string)
                    copied = true
                }
            }.padding(8)
            if truncated { Text("Large log: showing the beginning and end. Open GitHub for complete output.").foregroundStyle(AppTheme.secondary).padding(8) }
            ScrollView([.horizontal, .vertical]) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(rows, id: \.line.id) { row in
                        HStack(alignment: .top, spacing: 8) {
                            Text(String(row.line.id)).foregroundStyle(AppTheme.secondary).frame(width: 45, alignment: .trailing)
                            if row.line.group {
                                Button {
                                    if !groups.insert(row.line.id).inserted { groups.remove(row.line.id) }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: groups.contains(row.line.id) ? "chevron.down" : "chevron.right")
                                        Text(row.line.display)
                                    }.contentShape(Rectangle())
                                }.buttonStyle(.plain)
                            } else {
                                Text(row.line.display.isEmpty ? " " : row.line.display)
                                    .foregroundStyle(row.line.isError ? AppTheme.removed : row.line.text.contains("Classification:") ? AppTheme.folder : AppTheme.text)
                                    .textSelection(.enabled)
                            }
                        }.font(Font(AppPreferences.shared.value.style(.ci).family.isEmpty ? NSFont.monospacedSystemFont(ofSize: AppPreferences.shared.value.style(.ci).size - 1, weight: .regular) : AppPreferences.shared.value.style(.ci).nsFont()))
                            .padding(.leading, CGFloat(min(row.depth, 12)) * 10).padding(.vertical, 2).padding(.trailing, 12)
                            .fixedSize(horizontal: true, vertical: false)
                            .background(row.line.isError ? AppTheme.removed.opacity(0.12) : .clear)
                    }
                    if rows.isEmpty { Text("No matching output").foregroundStyle(AppTheme.secondary).padding(12) }
                }.padding(.vertical, 6)
            }.defaultScrollAnchor(.topLeading)
                .frame(height: min(420, max(100, CGFloat(rows.count) * 19 + 12)))
        }.background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(AppTheme.divider, lineWidth: 0.75))
    }
}
