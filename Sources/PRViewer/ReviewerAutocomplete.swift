import SwiftUI

struct ReviewerSuggestion: Codable, Identifiable, Equatable, Sendable {
    let login: String
    let name: String?
    var id: String { login.lowercased() }
}
struct ReviewerSearchData: Decodable, Sendable {
    struct Repository: Decodable, Sendable {
        struct Users: Decodable, Sendable { let nodes: [ReviewerSuggestion] }
        let assignableUsers: Users
    }
    let repository: Repository?
}
extension GitHubClient {
    @MainActor func reviewerSuggestions(repository: String, query: String) async throws -> [ReviewerSuggestion] {
        let parts = repository.split(separator: "/")
        guard parts.count == 2 else { throw GitHubFailure(message: "Choose a repository to search for reviewers.") }
        let result: ReviewerSearchData = try await graph("query($owner:String!,$name:String!,$query:String!) { repository(owner:$owner,name:$name) { assignableUsers(first:10,query:$query) { nodes { login name } } } }", variables: ["owner": String(parts[0]), "name": String(parts[1]), "query": query])
        guard let repo = result.repository else { throw GitHubFailure(message: "Reviewer suggestions are unavailable for this repository.") }
        return repo.assignableUsers.nodes
    }
}
enum ReviewerCompletion {
    static func selecting(_ login: String, in selected: [String], multiple: Bool) -> [String] { multiple ? adding(login, to: selected) : [login] }

    static func matches(_ users: [ReviewerSuggestion], excluding selected: [String]) -> [ReviewerSuggestion] {
        let excluded = Set(selected.map { $0.lowercased() })
        var seen = excluded
        return users.filter { seen.insert($0.id).inserted }
    }
    static func adding(_ login: String, to selected: [String]) -> [String] {
        selected.contains(where: { $0.caseInsensitiveCompare(login) == .orderedSame }) ? selected : selected + [login]
    }
}
enum DirectorySearch {
    static func matches(_ entries: [ReviewerSuggestion], query: String, selected: [String], teams: Bool) -> [ReviewerSuggestion] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "@")).lowercased()
        return ReviewerCompletion.matches(entries, excluding: selected).filter {
            (teams || !$0.login.contains("/")) && (term.isEmpty || $0.login.lowercased().contains(term) || ($0.name?.lowercased().contains(term) ?? false))
        }.sorted {
            let a = $0.login.lowercased().hasPrefix(term), b = $1.login.lowercased().hasPrefix(term)
            if a != b { return a }
            return $0.login.localizedCaseInsensitiveCompare($1.login) == .orderedAscending
        }
    }
}
// Lift suggestions above the Form so they never participate in sheet layout or
// get clipped by a form row. The anchor follows the input as selections change.
struct PickerDropdownAnchor {
    let bounds: Anchor<CGRect>
    let desiredHeight: CGFloat
    let content: (CGFloat) -> AnyView
}
struct PickerDropdownPreference: PreferenceKey {
    static var defaultValue: [PickerDropdownAnchor] { [] }
    static func reduce(value: inout [PickerDropdownAnchor], nextValue: () -> [PickerDropdownAnchor]) {
        value += nextValue()
    }
}
struct ReviewerAutocomplete: View {
    @Binding var selected: [String]
    @Binding var query: String
    let login: String
    let entries: [ReviewerSuggestion]
    var multiple = true
    var authors = false
    @FocusState private var focused: Bool
    @State private var highlighted = 0
    @State private var dismissed = false
    private var pickerEntries: [ReviewerSuggestion] {
        guard !login.isEmpty, !entries.contains(where: { $0.login.caseInsensitiveCompare(login) == .orderedSame }) else { return entries }
        return entries + [ReviewerSuggestion(login: login, name: nil)]
    }
    var visible: [ReviewerSuggestion] { Array(DirectorySearch.matches(pickerEntries, query: query, selected: selected, teams: !authors).prefix(20)) }
    private func selectionLabel(_ value: String) -> String {
        guard let name = pickerEntries.first(where: { $0.login.caseInsensitiveCompare(value) == .orderedSame })?.name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return value.contains("/") ? value : "@" + value }
        return name + " (@" + value + ")"
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(authors ? "Authors" : "Requested reviewers")
            ForEach(selected, id: \.self) { value in
                HStack {
                    Label(selectionLabel(value), systemImage: value.contains("/") ? "person.3" : "person")
                    Spacer()
                    Button { selected.removeAll { $0 == value } } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).accessibilityLabel("Remove " + value).help("Remove")
                }.padding(6).background(AppTheme.subtle, in: Capsule())
            }
            TextField("Search", text: $query, prompt: Text(authors ? "name or username" : "name, username, or team")).textFieldStyle(AppTextFieldStyle()).labelsHidden().accessibilityLabel(authors ? "Author search" : "Reviewer search").focused($focused)
                .onKeyPress(.downArrow) { guard !visible.isEmpty else { return .ignored }; highlighted = min(highlighted + 1, visible.count - 1); return .handled }
                .onKeyPress(.upArrow) { highlighted = max(highlighted - 1, 0); return .handled }
                .onKeyPress(.return) { accept(); return .handled }
                .onKeyPress(.tab) { if !query.isEmpty && !dismissed { accept() }; return .ignored }
                .onKeyPress(.escape) {
                    guard !query.isEmpty && !dismissed else { return .ignored }
                    dismissed = true; return .handled
                }
                .anchorPreference(key: PickerDropdownPreference.self, value: .bounds) { anchor in
                    focused && !query.isEmpty && !dismissed
                        ? [PickerDropdownAnchor(bounds: anchor, desiredHeight: min(CGFloat(visible.count) * 48, 160) + 16, content: { height in AnyView(suggestions(height: height)) })] : []
                }

        }.onChange(of: query) { _, _ in highlighted = 0; dismissed = false }
    }
    private func suggestions(height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 8) {
                if visible.isEmpty { Text(authors ? "No cached matches. You can add a username manually." : "No cached matches. You can add a username or org/team manually.").font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary) }
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(Array(visible.enumerated()), id: \.element.id) { index, entry in
                                Button { choose(entry.login) } label: {
                                    HStack {
                                        Image(systemName: entry.login.contains("/") ? "person.3" : "person")
                                        Text(selectionLabel(entry.login)).fontWeight(.medium)
                                            .multilineTextAlignment(.leading).lineLimit(2)
                                        Spacer()
                                    }.padding(8).contentShape(Rectangle())
                                }.buttonStyle(.plain).background(index == highlighted ? AppTheme.selected : .clear).id(entry.id)
                            }
                        }
                    }.frame(height: max(0, height - 16))
                        .onChange(of: highlighted) { _, index in if visible.indices.contains(index) { proxy.scrollTo(visible[index].id) } }
                }
        }
        .padding(8)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(AppTheme.border, lineWidth: 0.75))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
    }
    func choose(_ value: String) { selected = ReviewerCompletion.selecting(value, in: selected, multiple: multiple); query = ""; focused = true }
    func accept() {
        if query.lowercased() == "@me" { choose(login) }
        else if !visible.isEmpty && !dismissed { choose(visible[min(highlighted, visible.count - 1)].login) }
        else { manual() }
    }
    func manual() {
        if let values = try? PRFilters.usernames(query, login: login, authors: authors) {
            if multiple { values.forEach(choose) } else if values.count == 1 { choose(values[0]) }
        }
    }
}
