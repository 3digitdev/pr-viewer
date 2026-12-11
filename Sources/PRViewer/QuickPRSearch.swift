import SwiftUI

struct CachedPR: Codable, Sendable {
    let number: Int
    let title: String
    let author: String
    var additions: Int? = nil
    var deletions: Int? = nil
    var createdAt: String? = nil
    var closedAt: String? = nil
    static func matches(_ pr: Self, text: String, authors: [String] = [], authorName: String? = nil) -> Bool {
        guard authors.isEmpty || authors.contains(where: { $0.caseInsensitiveCompare(pr.author) == .orderedSame }) else { return false }
        let term = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let numberText = term.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        if !numberText.isEmpty, numberText.allSatisfy(\.isNumber) {
            return String(pr.number).contains(numberText) || pr.title.localizedCaseInsensitiveContains(term)
        }
        let searchable = [pr.title, pr.author, "@" + pr.author, authorName ?? ""].joined(separator: " ")
        return term.split(whereSeparator: \.isWhitespace).allSatisfy { searchable.localizedCaseInsensitiveContains(String($0)) }
    }
}
enum QuickPRLink {
    static func url(_ text: String, repository: String) throws -> URL? {
        let term = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let input = URL(string: term), let canonical = PRLink.githubURL(input),
              let linkedRepository = PRLink.repository(canonical) else { return nil }
        guard linkedRepository.caseInsensitiveCompare(repository) == .orderedSame else {
            throw GitHubFailure(message: "This PR belongs to " + linkedRepository + ", but the current repository is " + repository + ". Paste a PR link from " + repository + ".")
        }
        return canonical
    }
}
struct QuickPRSearch: View {
    @Bindable var store: ReviewStore
    let repository: String
    let open: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var query = ""
    @State private var results: [PullRequest] = []
    @State private var highlighted = 0
    @State private var loading = false
    @State private var opening = false
    @State private var failure = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Find a pull request").font(AppTheme.font(17, weight: .semibold))
            TextField("PR number, title, author, or GitHub URL", text: $query)
                .textFieldStyle(.plain).font(AppTheme.font(17)).multilineTextAlignment(.leading)
                .padding(10).background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(AppTheme.border, lineWidth: 0.75))
                .focused($focused).disabled(opening)
                .onKeyPress(.downArrow) { highlighted = min(highlighted + 1, max(0, results.count - 1)); return .handled }
                .onKeyPress(.upArrow) { highlighted = max(0, highlighted - 1); return .handled }
                .onSubmit { submit() }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(Array(results.enumerated()), id: \.element.id) { index, pr in
                            Button { choose(pr) } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(pr.title).font(TextAppearance.font(.pullRequests, offset: 2, weight: .medium)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                                    Text(pr.author.isEmpty ? pr.repository + " #\(String(pr.number))" : "#\(String(pr.number)) · \(store.authorLabel(pr.author))").font(TextAppearance.font(.pullRequests, offset: -1)).foregroundStyle(AppTheme.secondary)
                                    PRMetrics(pr: pr, stack: store.stackPosition(pr), textFont: TextAppearance.font(.pullRequests, offset: -1))
                                }.padding(.horizontal, 14).frame(minHeight: 76).background(index == highlighted ? AppTheme.selected : .clear, in: RoundedRectangle(cornerRadius: 6))
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain).id(pr.id).disabled(opening).help(pr.title)
                        }
                    }
                }.frame(height: 380)
                    .overlay {
                        if results.isEmpty {
                            if loading || opening { ProgressView().controlSize(.small) }
                            else {
                                Text(query.isEmpty ? "Type a PR number, title, author, or paste a GitHub URL" : "No matching pull requests")
                                    .font(AppTheme.font(19)).foregroundStyle(AppTheme.secondary)
                                    .multilineTextAlignment(.center)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .allowsHitTesting(false)
                            }
                        }
                    }
                    .onChange(of: highlighted) { _, index in if results.indices.contains(index) { proxy.scrollTo(results[index].id) } }
            }
            if let warning = store.quickPRError { Text("PR cache refresh failed: " + warning).font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary) }
            if !failure.isEmpty { Text(failure).foregroundStyle(.red).font(AppTheme.metadataFont) }
        }.padding(20).frame(width: 560).appAppearance()
            .onAppear { focused = true }
            .onExitCommand { if !opening { dismiss() } }
            .interactiveDismissDisabled(opening)
            .task(id: "\(query)|\(store.quickPRVersion)") { await search() }
    }
    private func search() async {
        highlighted = 0; failure = ""
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { results = []; loading = false; return }
        loading = true; results = []
        do {
            let found: [PullRequest]
            if let linked = try linkedPR() {
                found = [linked]
            } else if store.demo {
                found = fixtures.filter { $0.repository == repository && ($0.title.localizedCaseInsensitiveContains(term) || String($0.number) == term.replacingOccurrences(of: "#", with: "")) }
            } else {
                let number = Int(term.trimmingCharacters(in: CharacterSet(charactersIn: "#")))
                let names = store.authorNames
                let matches = store.quickPRs.filter { CachedPR.matches($0, text: term, authorName: names[$0.author.lowercased()]) }.sorted {
                    if let number, ($0.number == number) != ($1.number == number) { return $0.number == number }
                    return false
                }
                if matches.isEmpty, let number, number > 0, !store.quickPRLoading {
                    try await Task.sleep(for: .milliseconds(250))
                    let item: APIPull = try await store.client.request("/repos/\(repository)/pulls/\(number)")
                    found = [PullRequest(number: item.number, repository: repository, title: item.title, author: item.user.login, requested: false, files: [], additions: item.additions, deletions: item.deletions, createdAt: item.created_at, closedAt: item.closed_at)]
                } else {
                    found = matches.map { $0.pull(repository: repository) }
                }
            }
            guard !Task.isCancelled else { return }
            results = found; loading = false
        } catch {
            guard !Task.isCancelled else { return }
            results = []; loading = false; Diagnostics.shared.record(error.localizedDescription); failure = error.localizedDescription
        }
    }
    private func linkedPR() throws -> PullRequest? {
        guard let canonical = try QuickPRLink.url(query, repository: repository) else { return nil }
        let reference = try store.referenceForURL(canonical.absoluteString)
        if reference.repository.caseInsensitiveCompare(repository) == .orderedSame,
           let cached = store.quickPRs.first(where: { $0.number == reference.number }) {
            return cached.pull(repository: reference.repository)
        }
        if store.demo { return reference }
        return PullRequest(number: reference.number, repository: reference.repository,
            title: "Open " + reference.repository + " #" + String(reference.number),
            author: "", requested: false, files: [])
    }
    private func submit() {
        do {
            // Parse directly on Enter as well: don't wait for the search task
            // after a paste, and never fetch details before dismissing the sheet.
            if let linked = try linkedPR() { choose(linked) }
            else if results.indices.contains(highlighted) { choose(results[highlighted]) }
        } catch { failure = error.localizedDescription }
    }
    private func choose(_ pr: PullRequest) {
        guard !opening else { return }
        opening = true
        guard store.prepareToOpen(pr) else { opening = false; return }
        dismiss()
        open(pr.id)
    }
}
