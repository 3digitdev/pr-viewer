import SwiftUI

enum WorkspaceView: String, CaseIterable {
    case review = "PR Review"
    case mine = "My PRs"
    var icon: String { self == .review ? "doc.text.magnifyingglass" : "person.crop.square" }
}

enum WorkspaceLocation: Hashable {
    case review, myPRList, myPRDetail
    var view: WorkspaceView { self == .review ? .review : .mine }
    var showsDetail: Bool { self != .myPRList }
}

struct ViewsNavigation: View {
    @Binding var selection: WorkspaceView
    var commandHeld = false
    var body: some View {
        VStack(spacing: 8) {
            ForEach(WorkspaceView.allCases, id: \.self) { view in
                Button { selection = view } label: {
                    VStack(spacing: 8) {
                        HStack(spacing: 4) {
                            Image(systemName: view.icon).font(.system(size: 25, weight: .regular))
                            if commandHeld {
                                Text(view == .review ? "⌘1" : "⌘2")
                                    .font(AppTheme.font(10, weight: .medium)).foregroundStyle(AppTheme.secondary)
                            }
                        }
                        Text(view.rawValue).font(AppTheme.font(11, weight: selection == view ? .semibold : .medium))
                    }
                    .foregroundStyle(selection == view ? AppTheme.success : AppTheme.secondary)
                    .frame(width: 70, height: 74)
                    .background(selection == view ? AppTheme.selected : .clear, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(alignment: .leading) {
                        if selection == view { Capsule().fill(AppTheme.success).frame(width: 3, height: 28) }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 10))
                }.buttonStyle(.plain)
                    .accessibilityLabel(view.rawValue)
                    .accessibilityAddTraits(selection == view ? .isSelected : [])
            }
            Spacer()
        }.padding(.top, 8).frame(width: 82).frame(maxHeight: .infinity)
            .background(AppTheme.subtle)
            .overlay(alignment: .trailing) { Rectangle().fill(AppTheme.divider).frame(width: 1) }
    }
}

struct MyPRsView: View {
    @Bindable var store: ReviewStore
    let repository: String
    let refreshToken: UUID
    let open: (StackPR, String) -> Void
    let account: () -> Void
    @Bindable var directory: MyPRDirectory
    @State private var showAuthorPicker = false
    private var author: String { directory.authorLogin(current: store.login) }
    private var scope: String { store.account.lowercased() + "|" + repository.lowercased() + "|" + author.lowercased() }
    private var visible: [StackPR] {
        let term = directory.search.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.isEmpty ? directory.items : directory.items.filter {
            $0.title.localizedCaseInsensitiveContains(term) || String($0.number).contains(term.trimmingCharacters(in: CharacterSet(charactersIn: "#")))
        }
    }
    private var attention: Int { directory.items.filter { ["FAILURE", "ERROR"].contains($0.ci) || $0.reviewDecision == "CHANGES_REQUESTED" }.count }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("My PRs").font(AppTheme.font(25, weight: .semibold))
                    HStack(spacing: 6) {
                        Text(repository).foregroundStyle(AppTheme.secondary)
                        if !store.login.isEmpty {
                            Text("·").foregroundStyle(AppTheme.secondary)
                            Button { showAuthorPicker = true } label: {
                                HStack(spacing: 5) { Text(store.authorLabel(author)); Image(systemName: "chevron.down").font(AppTheme.smallMetadataFont) }
                            }.buttonStyle(.plain).foregroundStyle(AppTheme.folder).help("Choose whose PRs to view")
                                .popover(isPresented: $showAuthorPicker) {
                                    MyPRAuthorPicker(store: store, repository: repository, selected: author) { login in
                                        directory.selectAuthor(login, current: store.login); showAuthorPicker = false
                                    }
                                }
                        }
                    }
                }
                Spacer()
                TextField("Search PRs…", text: $directory.search).frame(width: 280)
                Button { Task { await directory.load(store: store, repository: repository, force: true) } } label: {
                    HStack(spacing: 6) {
                        if directory.loading { ProgressView().controlSize(.small) }
                        else { Image(systemName: "arrow.clockwise") }
                        Text("Refresh")
                    }
                }.disabled(directory.loading || store.demo || store.login.isEmpty)
            }.padding(24)
            if !store.demo && !store.login.isEmpty {
                HStack(spacing: 24) {
                    metric("Open", count: directory.items.count, color: AppTheme.text)
                    metric("Needs attention", count: attention, color: attention > 0 ? AppTheme.removed : AppTheme.secondary)
                    metric("Drafts", count: directory.items.filter(\.isDraft).count, color: AppTheme.secondary)
                }.padding(.horizontal, 24).padding(.bottom, 20)
            }
            Divider()
            if !directory.failure.isEmpty {
                HStack {
                    Image(systemName: "exclamationmark.triangle")
                    Text(directory.failure).textSelection(.enabled)
                    Spacer()
                    Button("Retry") { Task { await directory.load(store: store, repository: repository, force: true) } }.disabled(directory.loading)
                }.font(AppTheme.metadataFont).foregroundStyle(AppTheme.removed).padding(16)
            }
            if store.demo || store.login.isEmpty {
                empty("Sign in to see your PRs", detail: "Use your GitHub account to manage your open pull requests.") {
                    Button("GitHub account…", action: account)
                }
            } else if directory.items.isEmpty && directory.loading {
                ProgressView("Loading PRs…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if visible.isEmpty {
                empty(directory.failure.isEmpty ? (directory.search.isEmpty ? "No open PRs" : "No matching PRs") : "Couldn’t load PRs",
                      detail: directory.search.isEmpty ? (directory.failure.isEmpty ? "Open PRs by @\(author) in this repository will appear here." : "Try refreshing to reconnect to GitHub.") : "Try another title or PR number.") { EmptyView() }
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(visible) { member in
                            MyPRCard(member: member, repository: repository, open: { tab in open(member, tab) })
                        }
                    }.scrollTargetLayout().padding(24)
                }.scrollPosition(id: $directory.scrollPosition, anchor: .top)
            }
        }.background(AppTheme.surface)
            .task(id: scope + "|" + refreshToken.uuidString) {
                let force = directory.lastRefresh != refreshToken
                directory.lastRefresh = refreshToken
                await directory.load(store: store, repository: repository, force: force)
            }
    }
    private func metric(_ title: String, count: Int, color: Color) -> some View {
        HStack(spacing: 7) {
            Text(String(count)).font(AppTheme.font(20, weight: .semibold)).foregroundStyle(color)
            Text(title).foregroundStyle(AppTheme.secondary)
        }
    }
    private func empty<Content: View>(_ title: String, detail: String, @ViewBuilder action: () -> Content) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "person.crop.square").font(.system(size: 32)).foregroundStyle(AppTheme.secondary)
            Text(title).font(AppTheme.font(19, weight: .medium))
            Text(detail).foregroundStyle(AppTheme.secondary)
            action()
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

}

private struct MyPRAuthorPicker: View {
    @Bindable var store: ReviewStore
    let repository: String
    let selected: String
    let choose: (String) -> Void
    @State private var search = ""
    @State private var remote: [ReviewerSuggestion] = []
    @State private var loading = false
    @State private var failure = ""
    private var matches: [ReviewerSuggestion] {
        let current = ReviewerSuggestion(login: store.login, name: store.authorNames[store.login.lowercased()])
        return DirectorySearch.matches([current] + store.directoryEntries + remote, query: search, selected: [], teams: false)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Search name or username…", text: $search)
            if loading { ProgressView().controlSize(.small) }
            if !failure.isEmpty { Text(failure).font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary) }
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(matches) { person in
                        Button { choose(person.login) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    if let name = person.name, !name.isEmpty { Text(name).fontWeight(.medium) }
                                    Text("@" + person.login).foregroundStyle(AppTheme.secondary)
                                }
                                Spacer()
                                if person.login.caseInsensitiveCompare(selected) == .orderedSame { Image(systemName: "checkmark") }
                            }.padding(8).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }.frame(height: 300).overlay {
                if matches.isEmpty && !loading { Text("No matching people").foregroundStyle(AppTheme.secondary) }
            }
        }.padding(14).frame(width: 360)
            .task(id: search) {
                remote = []; failure = ""
                let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !term.isEmpty else { loading = false; return }
                loading = true
                do {
                    try await Task.sleep(for: .milliseconds(250))
                    let found = try await store.client.reviewerSuggestions(repository: repository, query: term)
                    guard !Task.isCancelled else { return }
                    remote = found; loading = false
                } catch {
                    guard !Task.isCancelled else { return }
                    failure = "Live search unavailable; showing cached people."; loading = false
                }
            }
    }
}

private struct MyPRCard: View {
    let member: StackPR
    let repository: String
    @State private var copied = false
    let open: (String) -> Void
    private var ciColor: Color { member.ci == "SUCCESS" ? AppTheme.success : ["FAILURE", "ERROR"].contains(member.ci) ? AppTheme.removed : AppTheme.secondary }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "arrow.triangle.pull")
                    .font(.system(size: 20)).foregroundStyle(member.isDraft ? AppTheme.secondary : AppTheme.success)
                VStack(alignment: .leading, spacing: 6) {
                    Button { open("Diff") } label: {
                        Text(member.title).font(TextAppearance.font(.pullRequests, offset: 4, weight: .semibold)).multilineTextAlignment(.leading)
                    }.buttonStyle(.plain).help(member.title)
                    HStack(spacing: 10) {
                        Text("#" + String(member.number)).foregroundStyle(AppTheme.secondary)
                        LineChanges(additions: member.additions, deletions: member.deletions)
                        if let count = member.changedFiles { Text("\(count) \(count == 1 ? "file" : "files")").foregroundStyle(AppTheme.secondary) }
                        if let age = PRAge.label(createdAt: member.createdAt) { Text(age).foregroundStyle(AppTheme.secondary) }
                        if let head = member.headRefName, let base = member.baseRefName { Text(head + " → " + base).foregroundStyle(AppTheme.secondary).lineLimit(1) }
                    }.font(TextAppearance.font(.pullRequests, offset: -1))
                }
                Spacer()
                Button {
                    NSPasteboard.general.clearContents(); NSPasteboard.general.setString("https://github.com/\(repository)/pull/\(member.number)", forType: .string); copied = true
                } label: { Label(copied ? "Copied" : "Copy link", systemImage: copied ? "checkmark" : "link") }
            }
            HStack(spacing: 18) {
                Label(member.ci == "NONE" ? "No CI" : "CI " + member.ci.replacingOccurrences(of: "_", with: " ").capitalized,
                      systemImage: member.ci == "SUCCESS" ? "checkmark.circle" : ["FAILURE", "ERROR"].contains(member.ci) ? "xmark.circle" : "clock")
                    .foregroundStyle(ciColor)
                Label(member.reviewLabel, systemImage: member.reviewDecision == "APPROVED" ? "checkmark.seal" : "person.crop.circle")
                    .foregroundStyle(member.reviewDecision == "APPROVED" ? AppTheme.success : AppTheme.secondary)
                Text("\(member.reviewThreads.totalCount) threads · \(member.comments.totalCount) comments").foregroundStyle(AppTheme.secondary)
                Spacer()
                Button("CI", systemImage: "checklist") { open("CI") }
                Button("Comments", systemImage: "bubble.left.and.bubble.right") { open("Conversations") }
            }.font(TextAppearance.font(.pullRequests, offset: -1))
        }.padding(18).background(AppTheme.subtle, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(AppTheme.border, lineWidth: 0.5))
            .contentShape(RoundedRectangle(cornerRadius: 10))
            .onTapGesture { open("Diff") }
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: "Open pull request") { open("Diff") }
    }
}
