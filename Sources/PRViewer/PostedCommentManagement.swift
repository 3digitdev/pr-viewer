import SwiftUI

struct PostedCommentAccess: Decodable, Sendable {
    struct Node: Decodable, Sendable {
        struct Pull: Decodable, Sendable {
            struct Repo: Decodable, Sendable { let nameWithOwner: String }
            let number: Int; let repository: Repo
        }
        let id: String; let viewerDidAuthor: Bool; let viewerCanUpdate: Bool; let viewerCanDelete: Bool
        let pullRequest: Pull
    }
    let node: Node?
}
struct PostedCommentMutation: Decodable, Sendable {
    struct Updated: Decodable, Sendable {
        struct Comment: Decodable, Sendable { let id: String; let body: String }
        let pullRequestReviewComment: Comment?
    }
    struct Deleted: Decodable, Sendable { let clientMutationId: String? }
    let updatePullRequestReviewComment: Updated?
    let deletePullRequestReviewComment: Deleted?
}
extension ReviewStore {
    func changePostedComment(_ comment: ThreadComment, pr: PullRequest, body: String?) async throws {
        guard !posting else { throw GitHubFailure(message: "Another submission is in progress.") }
        guard !demo else { throw GitHubFailure(message: "Connect to GitHub to update comments.") }
        if let body, body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { throw GitHubFailure(message: "Enter a comment first.") }
        posting = true; defer { posting = false }
        let epoch = detailEpoch
        let user: APIUser = try await client.request("/user")
        guard user.login.caseInsensitiveCompare(login) == .orderedSame else { throw GitHubFailure(message: "The active GitHub account changed. Reconnect before updating comments.") }
        let access: PostedCommentAccess = try await client.graph("query($id:ID!) { node(id:$id) { ... on PullRequestReviewComment { id viewerDidAuthor viewerCanUpdate viewerCanDelete pullRequest { number repository { nameWithOwner } } } } }", variables: ["id": comment.id])
        guard let node = access.node, node.id == comment.id, node.viewerDidAuthor,
              node.pullRequest.number == pr.number,
              node.pullRequest.repository.nameWithOwner.caseInsensitiveCompare(pr.repository) == .orderedSame,
              (body == nil ? node.viewerCanDelete : node.viewerCanUpdate) else { throw GitHubFailure(message: "GitHub does not allow you to change this comment on this PR.") }
        guard epoch == detailEpoch, !Task.isCancelled else { throw CancellationError() }
        if let body {
            let result: PostedCommentMutation = try await client.graph("mutation($id:ID!,$body:String!) { updatePullRequestReviewComment(input:{pullRequestReviewCommentId:$id,body:$body}) { pullRequestReviewComment { id body } } }", variables: ["id": comment.id, "body": body])
            guard let updated = result.updatePullRequestReviewComment?.pullRequestReviewComment,
                  updated.id == comment.id, updated.body == body else { throw GitHubFailure(message: "GitHub did not confirm the edit. Check GitHub before retrying.") }
        } else {
            let receipt = UUID().uuidString
            let result: PostedCommentMutation = try await client.graph("mutation($id:ID!,$receipt:String!) { deletePullRequestReviewComment(input:{id:$id,clientMutationId:$receipt}) { clientMutationId } }", variables: ["id": comment.id, "receipt": receipt])
            guard result.deletePullRequestReviewComment?.clientMutationId == receipt else { throw GitHubFailure(message: "GitHub did not confirm deletion. Refresh before retrying.") }
        }
        guard epoch == detailEpoch else { return }
        activity = body == nil ? "Comment deleted on GitHub." : "Comment updated on GitHub."
        await loadThreads(pr, force: true)
    }
}
struct PostedCommentActions: View {
    @Bindable var store: ReviewStore
    let pr: PullRequest
    let comment: ThreadComment
    @State private var editing = false
    @State private var confirmingDelete = false
    @State private var deleting = false
    @State private var failure = ""
    var body: some View {
        if comment.viewerDidAuthor == true {
            HStack(spacing: 6) {
                if comment.viewerCanUpdate == true { Button("Edit") { editing = true }.disabled(store.posting) }
                if comment.viewerCanDelete == true { Button("Delete", role: .destructive) { confirmingDelete = true }.disabled(store.posting) }
                if deleting { ProgressView().controlSize(.small) }
            }.buttonStyle(AppButtonStyle())
            .sheet(isPresented: $editing) { PostedCommentEditor(store: store, pr: pr, comment: comment) }
            .confirmationDialog("Delete this posted comment?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete comment", role: .destructive) {
                    deleting = true; failure = ""
                    Task { @MainActor in
                        defer { deleting = false }
                        do { try await store.changePostedComment(comment, pr: pr, body: nil) }
                        catch { failure = error.localizedDescription }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: { Text("This permanently deletes the comment from GitHub.") }
            .alert("Couldn’t delete comment", isPresented: Binding(get: { !failure.isEmpty }, set: { if !$0 { failure = "" } })) {
                Button("OK") { failure = "" }
            } message: { Text(failure) }
        }
    }
}
struct PostedCommentEditor: View {
    @Bindable var store: ReviewStore
    let pr: PullRequest
    let comment: ThreadComment
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    @State private var failure = ""
    init(store: ReviewStore, pr: PullRequest, comment: ThreadComment) {
        self.store = store; self.pr = pr; self.comment = comment
        _text = State(initialValue: comment.body)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Edit comment").font(AppTheme.font(21, weight: .semibold))
            CommentEditor(text: $text, suggestion: nil, codeLanguage: "", disabled: store.posting).frame(width: 640)
            if !failure.isEmpty { Text(failure).foregroundStyle(AppTheme.removed).frame(width: 640, alignment: .leading) }
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).disabled(store.posting)
                Spacer()
                if store.posting { ProgressView().controlSize(.small) }
                Button("Save changes") {
                    Task { @MainActor in
                        do { try await store.changePostedComment(comment, pr: pr, body: text); dismiss() }
                        catch { failure = error.localizedDescription + " Your text is retained here. Check GitHub before retrying an uncertain edit." }
                    }
                }.buttonStyle(AppButtonStyle(primary: true)).formSubmitShortcut()
                    .disabled(store.posting || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || text == comment.body)
            }
        }.padding(24).appAppearance().interactiveDismissDisabled(store.posting)
            .onAppear { store.replyEditorCount += 1 }
            .onDisappear { store.replyEditorCount = max(0, store.replyEditorCount - 1) }
    }
}
