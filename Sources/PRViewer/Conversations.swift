import SwiftUI

struct GraphPage: Decodable, Sendable { let hasNextPage: Bool; let endCursor: String? }
struct GraphConnection<Node: Decodable & Sendable>: Decodable, Sendable { var nodes: [Node]; let pageInfo: GraphPage }
struct ThreadComment: Decodable, Identifiable, Sendable {
    let id: String
    let author: APIUser?
    let body: String
    let createdAt: String
    let url: String
    let diffHunk: String
    var viewerCanUpdate: Bool? = nil
    var viewerCanDelete: Bool? = nil
    var viewerDidAuthor: Bool? = nil
    var isAgentComment: Bool {
        guard let login = author?.login.lowercased() else { return false }
        return ["claude", "claude[bot]", "claude-code", "claude-code[bot]", "coderabbitai", "coderabbitai[bot]"].contains(login) || login.hasSuffix("[bot]") || login.hasSuffix("-workflow-bot")
    }
    func agentCopy(repository: String, number: Int, location: String) -> String {
        "PR: \(repository)#\(number)\n\(location)\n\(url)\n\n\(body)"
    }
}
struct ReviewThread: Decodable, Identifiable, Sendable {
    let id: String
    let path: String
    let line: Int?
    let originalLine: Int?
    var startLine: Int? = nil
    var originalStartLine: Int? = nil
    let diffSide: String
    let isResolved: Bool
    let isOutdated: Bool
    let viewerCanReply: Bool
    let viewerCanResolve: Bool
    let viewerCanUnresolve: Bool
    var comments: GraphConnection<ThreadComment>
    var location: String { "\(path) • \(isOutdated ? "original review" : (diffSide == "LEFT" ? "original" : "modified")) line \(line ?? originalLine ?? 0)" }
}
struct GraphEnvelope<Value: Decodable & Sendable>: Decodable, Sendable {
    struct Failure: Decodable, Sendable { let message: String }
    let data: Value?
    let errors: [Failure]?
    func value() throws -> Value {
        if let errors, !errors.isEmpty { throw GitHubFailure(message: errors.map(\.message).joined(separator: "\n")) }
        guard let data else { throw GitHubFailure(message: "GitHub returned no conversation data.") }
        return data
    }
}
struct ThreadPageData: Decodable, Sendable {
    struct Repo: Decodable, Sendable {
        struct Pull: Decodable, Sendable { let reviewThreads: GraphConnection<ReviewThread> }
        let pullRequest: Pull?
    }
    let repository: Repo?
}
struct ThreadCommentsData: Decodable, Sendable {
    struct Node: Decodable, Sendable { let comments: GraphConnection<ThreadComment> }
    let node: Node?
}
struct ThreadAccessData: Decodable, Sendable {
    struct Node: Decodable, Sendable {
        struct Pull: Decodable, Sendable {
            struct Repo: Decodable, Sendable { let nameWithOwner: String }
            let number: Int; let repository: Repo
        }
        let viewerCanReply: Bool; let viewerCanResolve: Bool; let viewerCanUnresolve: Bool
        let pullRequest: Pull
    }
    let node: Node?
}
struct ReplyResult: Decodable, Sendable {
    struct Payload: Decodable, Sendable { struct Comment: Decodable, Sendable { let id: String }; let comment: Comment? }
    let addPullRequestReviewThreadReply: Payload?
}
struct ResolutionResult: Decodable, Sendable {
    struct Payload: Decodable, Sendable { struct Thread: Decodable, Sendable { let id: String; let isResolved: Bool }; let thread: Thread? }
    let resolveReviewThread: Payload?
    let unresolveReviewThread: Payload?
}
extension GitHubClient {
    @MainActor func graph<T: Decodable & Sendable>(_ query: String, variables: [String: Any]) async throws -> T {
        let body = try JSONSerialization.data(withJSONObject: ["query": query, "variables": variables])
        let envelope: GraphEnvelope<T> = try await request("/graphql", method: "POST", body: body)
        return try envelope.value()
    }
    @MainActor func reviewThreads(repository: String, number: Int) async throws -> [ReviewThread] {
        let parts = repository.split(separator: "/")
        guard parts.count == 2 else { throw GitHubFailure(message: "Invalid repository.") }
        let query = """
        query($owner:String!, $name:String!, $number:Int!, $after:String) {
          repository(owner:$owner,name:$name) { pullRequest(number:$number) {
            reviewThreads(first:100,after:$after) {
              nodes { id path line originalLine startLine originalStartLine diffSide isResolved isOutdated viewerCanReply viewerCanResolve viewerCanUnresolve
                comments(first:100) { nodes { id author { login } body createdAt url diffHunk viewerCanUpdate viewerCanDelete viewerDidAuthor } pageInfo { hasNextPage endCursor } }
              } pageInfo { hasNextPage endCursor }
            }
          } }
        }
        """
        var result: [ReviewThread] = [], cursor: String?
        var cursors: Set<String> = []
        for _ in 0..<100 {
            let data: ThreadPageData = try await graph(query, variables: ["owner": String(parts[0]), "name": String(parts[1]), "number": number, "after": cursor as Any? ?? NSNull()])
            guard let page = data.repository?.pullRequest?.reviewThreads else { throw GitHubFailure(message: "Pull request conversations are unavailable.") }
            result += page.nodes
            if !page.pageInfo.hasNextPage { break }
            guard let next = page.pageInfo.endCursor, cursors.insert(next).inserted, cursors.count < 100 else { throw GitHubFailure(message: "GitHub returned an invalid conversation cursor.") }
            cursor = next
            if result.count >= 10000 { throw GitHubFailure(message: "Too many conversations to load completely.") }
        }
        for index in result.indices {
            var page = result[index].comments
            var seen = Set<String>()
            while page.pageInfo.hasNextPage {
                guard let after = page.pageInfo.endCursor, seen.insert(after).inserted else { throw GitHubFailure(message: "GitHub returned an invalid reply cursor.") }
                let data: ThreadCommentsData = try await graph("query($id:ID!,$after:String!) { node(id:$id) { ... on PullRequestReviewThread { comments(first:100,after:$after) { nodes { id author { login } body createdAt url diffHunk viewerCanUpdate viewerCanDelete viewerDidAuthor } pageInfo { hasNextPage endCursor } } } } }", variables: ["id": result[index].id, "after": after])
                guard let next = data.node?.comments else { throw GitHubFailure(message: "Conversation no longer available. Refresh to try again.") }
                result[index].comments.nodes += next.nodes; page = next
                if seen.count >= 100 { throw GitHubFailure(message: "Too many replies to load completely.") }
            }
        }
        return result
    }
}

struct CommentNavigation {
    let id = UUID()
    let pr: String
    let file: String
    let thread: String
}

struct ConversationsView: View {
    @Bindable var store: ReviewStore
    let pr: PullRequest
    let selectedFile: String?
    let openFile: (String) -> Void
    @State private var filter = "All"
    @State private var currentFile = false
    var threads: [ReviewThread] { store.threads[pr.id] ?? [] }
    var visible: [ReviewThread] {
        threads.filter { (!currentFile || $0.path == selectedFile) && (filter == "All" || (filter == "Resolved" ? $0.isResolved : !$0.isResolved)) }
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                AppSegments(title: "Conversations", selection: $filter, options: [("All", "All"), ("Open", "Open"), ("Resolved", "Resolved")]).frame(width: 250)
                Toggle("Current file", isOn: $currentFile).disabled(selectedFile == nil)
                Spacer()
                Button("Refresh", systemImage: "arrow.clockwise") { Task { await store.loadThreads(pr, force: true) } }.disabled(store.loadingThreads.contains(pr.id) || store.posting)
            }.padding(12)
            Divider()
            if store.loadingThreads.contains(pr.id) { ProgressView("Loading conversations…").padding() }
            if let failure = store.threadErrors[pr.id] { Text(failure).foregroundStyle(.red).padding().textSelection(.enabled) }
            ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(visible) { thread in
                        ReviewThreadCard(store: store, pr: pr, thread: thread, showContext: true, navigationThreads: visible, navigate: { destination in
                            store.threadExpansion[store.account + "|" + pr.id + "|" + destination.id] = true
                            withAnimation { proxy.scrollTo(destination.id, anchor: .top) }
                        }) {
                            store.threadExpansion[store.account + "|" + pr.id + "|" + thread.id] = true
                            store.commentNavigation = CommentNavigation(pr: pr.id, file: thread.path, thread: thread.id)
                            openFile(thread.path)
                        }.id(thread.id)

                    }
                }.padding(16)
            }.overlay {
                if visible.isEmpty && !store.loadingThreads.contains(pr.id) && store.threadErrors[pr.id] == nil {
                    ContentUnavailableView("No conversations", systemImage: "bubble.left.and.bubble.right", description: Text(threads.isEmpty ? "This PR has no published review threads." : "No threads match these filters."))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        }
        .task(id: pr.id) { if pr.number > 0 { await store.loadThreads(pr) } }
    }
}
struct ThreadReplyComposer: View {
    @Bindable var store: ReviewStore
    let pr: PullRequest
    let thread: ReviewThread
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var failure = ""
    var key: String { "threadReply.\(store.account).\(thread.id)" }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Reply to conversation").font(.title2.bold())
            Text(thread.location).font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary)
            TextEditor(text: $text).frame(width: 540, height: 180).border(.separator).disabled(store.posting)
            Text("Post reply publishes immediately to GitHub. Unsent text stays on this Mac.").font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary)
            if !failure.isEmpty { Text(failure).foregroundStyle(.red).frame(width: 540, alignment: .leading) }
            HStack {
                Button("Cancel") { dismiss() }.disabled(store.posting)
                Spacer()
                if store.posting { ProgressView().controlSize(.small) }
                Button("Post reply") {
                    Task {
                        do { try await store.reply(text, thread: thread, pr: pr); UserDefaults.standard.removeObject(forKey: key); text = ""; dismiss() }
                        catch { Diagnostics.shared.record(error.localizedDescription); failure = error.localizedDescription + " Text retained. Check GitHub before retrying an uncertain submission." }
                    }
                }.buttonStyle(AppButtonStyle(primary: true)).formSubmitShortcut().disabled(store.posting || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.padding(24).interactiveDismissDisabled(store.posting)
            .onAppear { store.replyEditorCount += 1; text = UserDefaults.standard.string(forKey: key) ?? "" }
            .onDisappear { store.replyEditorCount = max(0, store.replyEditorCount - 1) }
            .onChange(of: text) { _, value in UserDefaults.standard.set(value, forKey: key) }
    }
}

struct ReviewThreadCard: View {
    @Bindable var store: ReviewStore
    let pr: PullRequest
    let thread: ReviewThread
    var showContext = false
    var navigationThreads: [ReviewThread]?
    var navigate: ((ReviewThread) -> Void)?
    var openFile: (() -> Void)? = nil
    var expansionKey: String { store.account + "|" + pr.id + "|" + thread.id }
    var expanded: Bool { store.threadExpansion[expansionKey] ?? !thread.isResolved }
    @State private var reply: ReviewThread?
    @State private var copiedComment: String?
    init(store: ReviewStore, pr: PullRequest, thread: ReviewThread, showContext: Bool = false, navigationThreads: [ReviewThread]? = nil, navigate: ((ReviewThread) -> Void)? = nil, openFile: (() -> Void)? = nil) {
        self.store = store; self.pr = pr; self.thread = thread; self.showContext = showContext; self.openFile = openFile
        self.navigationThreads = navigationThreads; self.navigate = navigate
    }
    var orderedThreads: [ReviewThread] {
        if let navigationThreads { return navigationThreads }
        let files = Dictionary(uniqueKeysWithValues: pr.files.enumerated().map { ($0.element.id, $0.offset) })
        func position(_ thread: ReviewThread) -> Int {
            guard let file = pr.files.first(where: { $0.id == thread.path }) else { return Int.max }
            return store.threadAnchor(thread, file: file, pr: pr) ?? Int.max
        }
        return (store.threads[pr.id] ?? []).sorted {
            let lhs = files[$0.path] ?? Int.max, rhs = files[$1.path] ?? Int.max
            if lhs != rhs { return lhs < rhs }
            let a = position($0), b = position($1)
            return a == b ? $0.id < $1.id : a < b
        }
    }
    func neighbor(_ offset: Int) -> ReviewThread? {
        let ordered = orderedThreads
        guard let index = ordered.firstIndex(where: { $0.id == thread.id }), ordered.indices.contains(index + offset) else { return nil }
        return ordered[index + offset]
    }
    func moveComment(_ offset: Int) {
        guard let destination = neighbor(offset) else { return }
        if let navigate { navigate(destination); return }
        store.threadExpansion[store.account + "|" + pr.id + "|" + destination.id] = true
        store.commentNavigation = CommentNavigation(pr: pr.id, file: destination.path, thread: destination.id)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { store.threadExpansion[expansionKey] = !expanded } label: {
                    Label("\(thread.comments.nodes.count) \(thread.comments.nodes.count == 1 ? "comment" : "comments")", systemImage: expanded ? "chevron.down" : "chevron.right")
                }.buttonStyle(.plain).accessibilityLabel(expanded ? "Collapse conversation" : "Expand conversation")
                Spacer()
                if let openFile {
                    Button("Jump to diff", systemImage: "arrow.up.forward.square") { openFile() }
                        .disabled(!pr.files.contains { $0.id == thread.path })
                }
                HStack(spacing: 4) {
                    Button { moveComment(-1) } label: { Image(systemName: "chevron.up") }
                        .disabled(neighbor(-1) == nil).help("Previous").accessibilityLabel("Previous comment")
                    Button { moveComment(1) } label: { Image(systemName: "chevron.down") }
                        .disabled(neighbor(1) == nil).help("Next").accessibilityLabel("Next comment")
                }
            }.font(AppTheme.metadataFont)
                            HStack {
                                Label(thread.isResolved ? "Resolved" : "Open", systemImage: thread.isResolved ? "checkmark.circle" : "bubble.left").foregroundStyle(thread.isResolved ? .green : .primary)
                                if thread.isOutdated { Text("Outdated").foregroundStyle(.orange) }
                                Spacer()
                            }.font(AppTheme.metadataFont)
            if expanded {
                            if let openFile {
                                Button(thread.location) { openFile() }.buttonStyle(.link).disabled(!pr.files.contains { $0.id == thread.path })
                            } else { Text(thread.location).font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary) }
                            if thread.isOutdated {
                                Text("Historical comment · original code shown below").font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary)
                            }
                            if showContext, let context = thread.comments.nodes.first?.diffHunk, !context.isEmpty {
                                ScrollView(.horizontal) { Text(context.split(separator: "\n", omittingEmptySubsequences: false).suffix(8).joined(separator: "\n")).font(.system(.caption, design: .monospaced)).textSelection(.enabled) }.padding(10).background(.quaternary.opacity(0.4))
                            }
                            ForEach(thread.comments.nodes) { comment in
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(comment.author?.login ?? "Deleted account").fontWeight(.semibold)
                                        Text(comment.createdAt.replacingOccurrences(of: "T", with: " ").replacingOccurrences(of: "Z", with: " UTC")).foregroundStyle(AppTheme.secondary)
                                        Spacer()
                                        if comment.isAgentComment {
                                            Button(copiedComment == comment.id ? "Copied" : "Copy for agent", systemImage: "doc.on.doc") {
                                                NSPasteboard.general.clearContents()
                                                NSPasteboard.general.setString(comment.agentCopy(repository: pr.repository, number: pr.number, location: thread.location), forType: .string)
                                                copiedComment = comment.id
                                            }.buttonStyle(AppButtonStyle())
                                        }
                                        PostedCommentActions(store: store, pr: pr, comment: comment)
                                        if let url = URL(string: comment.url), url.scheme == "https", url.host == "github.com" { Link("GitHub", destination: url) }
                                    }.font(AppTheme.metadataFont)
                                    MarkdownComment(comment.body).frame(maxWidth: .infinity, alignment: .leading)
                                }.padding(.vertical, 6)
                                Divider()
                            }
                            HStack(spacing: 8) {
                                Spacer()
                                if thread.viewerCanReply { Button("Reply…", systemImage: "arrowshape.turn.up.left") { reply = thread }.disabled(store.posting) }
                                if store.resolvingThread == thread.id { ProgressView().controlSize(.small) }
                                if thread.isResolved ? thread.viewerCanUnresolve : thread.viewerCanResolve {
                                    Button(thread.isResolved ? "Reopen" : "Resolve") { Task { await store.setResolved(!thread.isResolved, thread: thread, pr: pr) } }.disabled(store.posting)
                                }
                            }
            }
        }.padding(16).frame(maxWidth: 760, alignment: .leading)
            .background(AppTheme.subtle, in: RoundedRectangle(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).stroke(AppTheme.divider, lineWidth: 0.75))
            .onChange(of: thread.isResolved) { _, resolved in store.threadExpansion[expansionKey] = !resolved }
            .sheet(item: $reply) { thread in ThreadReplyComposer(store: store, pr: pr, thread: thread) }
    }
}

// Outdated threads require a unique content match rather than a stale line number.
enum InlineThreadLayout {
    static func anchor(_ thread: ReviewThread, in file: ChangedFile) -> Int? {
        guard thread.path == file.id else { return nil }
        if !thread.isOutdated, let line = thread.line {
            return file.lines.first { row in
                row.kind != .header && (thread.diffSide == "LEFT" ? row.old : row.new) == line
            }?.id
        }
        // GitHub omits the current line for outdated threads. Never reuse originalLine
        // as a current coordinate: locate the original target text and context instead.
        guard thread.isOutdated, let hunk = thread.comments.nodes.first?.diffHunk else { return nil }
        let original = PatchParser.parse(hunk).filter { $0.kind != .header && (thread.diffSide == "LEFT" ? $0.old != nil : $0.new != nil) }
        let source = thread.diffSide == "LEFT" ? file.oldSource : file.newSource
        guard let source, let target = original.last, !target.text.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        let current = source.components(separatedBy: "\n")
        for count in stride(from: min(4, original.count), through: 1, by: -1) {
            let context = original.suffix(count).map(\.text)
            guard current.count >= count else { continue }
            let matches = (0...(current.count - count)).filter { Array(current[$0..<($0 + count)]) == context }
            if matches.count == 1 {
                let number = matches[0] + count
                return file.lines.first { $0.kind != .header && (thread.diffSide == "LEFT" ? $0.old : $0.new) == number }?.id
            }
        }
        // The target may have been edited. Keep the old hunk visible beside the
        // nearest unique surviving context, explicitly labeled as historical.
        if original.count > 2 {
            for gap in 1...min(80, original.count - 2) {
                let end = original.count - gap
                let context = original[max(0, end - 4)..<end].map(\.text)
                guard context.count >= 2, current.count >= context.count else { continue }
                let matches = (0...(current.count - context.count)).filter { Array(current[$0..<($0 + context.count)]) == context }
                if matches.count == 1 {
                    let number = matches[0] + context.count
                    if let row = file.lines.first(where: { $0.kind != .header && (thread.diffSide == "LEFT" ? $0.old : $0.new) == number }) { return row.id }
                }
            }
        }
        return nil
    }
}
struct InlineThreadGroup: View {
    @Bindable var store: ReviewStore
    let pr: PullRequest
    let file: ChangedFile
    let row: Int?
    var side: String? = nil
    var threads: [ReviewThread] {
        (store.threads[pr.id] ?? []).filter { $0.path == file.id && store.threadAnchor($0, file: file, pr: pr) == row && (side == nil || $0.diffSide == side) }
    }
    var body: some View {
        if !threads.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                if row == nil { Text("Conversations outside the current diff").font(.headline).padding(.top, 12) }
                ForEach(threads) { thread in
                    ReviewThreadCard(store: store, pr: pr, thread: thread, showContext: row == nil || thread.isOutdated)
                }
            }.padding(12)
        }
    }
}

struct InlineDraftGroup: View {
    @Bindable var store: ReviewStore
    let pr: PullRequest
    let file: ChangedFile
    let row: Int?
    var side: String? = nil
    @State private var submitting: UUID?
    @State private var submissionError = ""
    var comments: [ReviewComment] {
        store.comments.filter { comment in
            guard comment.pr == pr.id, comment.account == store.account, comment.file == file.id, side == nil || comment.side == side else { return false }
            let anchor = comment.commit == pr.head ? file.lines.first { $0.kind != .header && (comment.side == "LEFT" ? $0.old : $0.new) == comment.line }?.id : nil
            return anchor == row
        }
    }
    var body: some View {
        ForEach(comments) { comment in
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("\(comment.side == "LEFT" ? "Original" : "Modified") line\(comment.startLine.map { "s \($0)–" } ?? " ")\(comment.line)")
                    Spacer()
                    Text(comment.posted ? (store.demo ? "Simulated" : "Posted") : (comment.commit == pr.head ? "Draft" : "Outdated draft")).foregroundStyle(AppTheme.secondary)
                    if !comment.posted {
                        if submitting == comment.id { ProgressView().controlSize(.small) }
                        Button("Submit") {
                            submitting = comment.id; submissionError = ""
                            Task { @MainActor in
                                defer { submitting = nil }
                                do { try await store.send(pr: pr, event: "IMMEDIATE", summary: "", selected: [comment]) }
                                catch { submissionError = error.localizedDescription + " Draft retained. Check GitHub before retrying an uncertain submission." }
                            }
                        }.disabled(store.posting || submitting != nil || comment.commit != pr.head)
                        Button("Delete", role: .destructive) { store.comments.removeAll { $0.id == comment.id } }
                            .disabled(store.posting || submitting != nil)
                    }
                }.font(AppTheme.metadataFont).buttonStyle(AppButtonStyle()).fixedSize(horizontal: false, vertical: true)
                if !submissionError.isEmpty { Text(submissionError).foregroundStyle(AppTheme.removed) }
                MarkdownComment(comment.body)
            }.padding(12).background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(AppTheme.divider, lineWidth: 0.75)).padding(12)
        }
    }
}
