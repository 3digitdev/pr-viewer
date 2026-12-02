import SwiftUI

struct PRFilters: Codable, Equatable, Sendable {
    enum Lifecycle: String, Codable, CaseIterable { case open = "Open", closed = "Closed, unmerged", merged = "Merged", any = "Any" }
    enum Draft: String, Codable, CaseIterable { case any = "Any", draft = "Draft", ready = "Ready for review" }
    enum Review: String, Codable, CaseIterable { case any = "Any", none = "No reviews", required = "Review required", approved = "Approved", changes = "Changes requested" }
    enum Checks: String, Codable, CaseIterable { case any = "Any", success = "Passing", failure = "Failing", pending = "Pending" }
    var authors: [String] = []
    var reviewers: [String] = []
    var lifecycle: Lifecycle = .open
    var draft: Draft = .any
    var review: Review = .any
    var checks: Checks = .any
    func matches(_ other: Self) -> Bool {
        func normalized(_ source: Self) -> Self {
            var value = source
            value.authors = Array(Set(value.authors.map { $0.lowercased() })).sorted()
            value.reviewers = Array(Set(value.reviewers.map { $0.lowercased() })).sorted()
            return value
        }
        return normalized(self) == normalized(other)
    }
    var isDefault: Bool { self == PRFilters() }
    var summary: String {
        var values = [lifecycle.rawValue]
        if !authors.isEmpty { values.append("\(authors.count) authors") }
        if !reviewers.isEmpty { values.append("\(reviewers.count) reviewers") }
        if draft != .any { values.append(draft.rawValue) }
        if review != .any { values.append(review.rawValue) }
        if checks != .any { values.append("CI: " + checks.rawValue) }
        return values.joined(separator: " · ")
    }
    static func usernames(_ text: String, login: String, authors: Bool) throws -> [String] {
        let entries = text.components(separatedBy: CharacterSet.whitespacesAndNewlines.union(.init(charactersIn: ",;"))).filter { !$0.isEmpty }
        return try Array(Set(entries.map { raw in
            let value = raw.trimmingCharacters(in: CharacterSet(charactersIn: "@")).lowercased()
            if value == "me", !login.isEmpty { return login.lowercased() }
            let pattern = authors ? "^(?:app/)?[a-z0-9][a-z0-9-]*(?:\\[bot\\])?$" : "^[a-z0-9][a-z0-9-]*(?:/[a-z0-9][a-z0-9-]*)?$"
            guard value.count <= 100, value.range(of: pattern, options: .regularExpression) != nil else { throw GitHubFailure(message: "Invalid GitHub username: \(raw)") }
            return value
        })).sorted()
    }
    func query(section: String, repository: String?, login: String, text: String) -> String {
        var parts = ["is:pr"]
        switch lifecycle {
        case .open: parts += ["is:open"]
        case .closed: parts += ["is:closed", "is:unmerged"]
        case .merged: parts += ["is:merged"]
        case .any: break
        }
        if let repository, !repository.isEmpty { parts.append("repo:" + repository) }
        if section == "Awaiting review" && reviewers.isEmpty { parts.append("review-requested:" + login) }
        if section == "All pull requests" { parts.append("involves:" + login) }
        // Repeated author and review-requested qualifiers use GitHub's any-person semantics.
        parts += authors.map { "author:" + $0 }
        parts += reviewers.map { ($0.contains("/") ? "team-review-requested:" : "review-requested:") + $0 }
        if draft != .any { parts.append(draft == .draft ? "draft:true" : "draft:false") }
        switch review {
        case .any: break
        case .none: parts.append("review:none")
        case .required: parts.append("review:required")
        case .approved: parts.append("review:approved")
        case .changes: parts.append("review:changes_requested")
        }
        switch checks {
        case .any: break
        case .success: parts.append("status:success")
        case .failure: parts.append("status:failure")
        case .pending: parts.append("status:pending")
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { parts.append(trimmed) }
        return parts.joined(separator: " ")
    }
    func queries(section: String, repository: String?, login: String, text: String) -> [String] {
        let people = reviewers.filter { !$0.contains("/") }, teams = reviewers.filter { $0.contains("/") }
        guard !people.isEmpty && !teams.isEmpty else { return [query(section: section, repository: repository, login: login, text: text)] }
        var users = self, groups = self; users.reviewers = people; groups.reviewers = teams
        return [users.query(section: section, repository: repository, login: login, text: text), groups.query(section: section, repository: repository, login: login, text: text)]
    }

}
struct FilterPreferences {
    var defaults: UserDefaults = .standard
    func key(account: String, repository: String) -> String { "prFilters.v1.\(account.lowercased()).\(repository.lowercased())" }
    func activeSetID(account: String, repository: String) -> String? { defaults.string(forKey: key(account: account, repository: repository) + ".activeSet") }
    func saveActiveSetID(_ id: String?, account: String, repository: String) {
        let key = key(account: account, repository: repository) + ".activeSet"
        if let id { defaults.set(id, forKey: key) } else { defaults.removeObject(forKey: key) }
    }
    func load(account: String, repository: String) -> PRFilters {
        guard let data = defaults.data(forKey: key(account: account, repository: repository)), let filters = try? JSONDecoder().decode(PRFilters.self, from: data) else { return PRFilters() }
        return filters
    }
    func save(_ filters: PRFilters, account: String, repository: String) {
        if let data = try? JSONEncoder().encode(filters) { defaults.set(data, forKey: key(account: account, repository: repository)) }
    }
}
struct SavedFilterSet: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name: String
    var filters: PRFilters
}
struct SavedFilterPreferences {
    var defaults: UserDefaults = .standard
    private func key(account: String, repository: String) -> String { "savedPRFilters.v1.\(account.lowercased()).\(repository.lowercased())" }
    func load(account: String, repository: String) -> [SavedFilterSet] {
        guard let data = defaults.data(forKey: key(account: account, repository: repository)),
              let sets = try? JSONDecoder().decode([SavedFilterSet].self, from: data) else { return [] }
        return sets
    }
    func save(_ sets: [SavedFilterSet], account: String, repository: String) {
        if let data = try? JSONEncoder().encode(sets) { defaults.set(data, forKey: key(account: account, repository: repository)) }
    }
}
struct PRFilterEditor: View {
    let login: String
    let repository: String
    let apply: (PRFilters, String?) -> Void
    let directory: [ReviewerSuggestion]
    let directoryLoading: Bool
    let directoryWarning: String?
    let reloadDirectory: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var filters: PRFilters
    @State private var savedSets: [SavedFilterSet]
    @State private var selectedSet = ""
    @State private var setName = ""
    @State private var authorQuery = ""
    @State private var failure = ""
    @State private var reviewerQuery = ""
    init(filters: PRFilters, activeSetID: String? = nil, login: String, repository: String, directory: [ReviewerSuggestion], directoryLoading: Bool, directoryWarning: String?, reloadDirectory: @escaping () -> Void, apply: @escaping (PRFilters, String?) -> Void) {
        self.login = login; self.repository = repository; self.apply = apply; self.directory = directory
        self.directoryLoading = directoryLoading; self.directoryWarning = directoryWarning; self.reloadDirectory = reloadDirectory
        _filters = State(initialValue: filters)
        let sets = SavedFilterPreferences().load(account: login, repository: repository)
        _savedSets = State(initialValue: sets)
        if let saved = sets.first(where: { (activeSetID == nil || $0.id == activeSetID) && $0.filters.matches(filters) }) {
            _selectedSet = State(initialValue: saved.id); _setName = State(initialValue: saved.name)
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Filter pull requests").font(AppTheme.font(17, weight: .semibold))
            VStack(spacing: 8) {
                AppSelect(title: "Saved filters", selection: $selectedSet, options: [("New filter set", "")] + savedSets.map { ($0.name, $0.id) })
                    .onChange(of: selectedSet) { _, id in
                        if let saved = savedSets.first(where: { $0.id == id }) { filters = saved.filters; setName = saved.name }
                        else { setName = "" }
                        authorQuery = ""; reviewerQuery = ""; failure = ""
                    }
                HStack(spacing: 8) {
                    TextField("Filter set name", text: $setName).textFieldStyle(AppTextFieldStyle()).accessibilityLabel("Filter set name")
                    Button(selectedSet.isEmpty ? "Save" : "Update") { saveSet() }.disabled(setName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !authorQuery.isEmpty || !reviewerQuery.isEmpty)
                    Button { savedSets.removeAll { $0.id == selectedSet }; selectedSet = ""; setName = ""; persistSets() } label: { Image(systemName: "trash") }
                        .accessibilityLabel("Delete saved filter set").help("Delete saved filter set").disabled(selectedSet.isEmpty)
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
            ReviewerAutocomplete(selected: $filters.authors, query: $authorQuery, login: login, entries: directory, authors: true)
            ReviewerAutocomplete(selected: $filters.reviewers, query: $reviewerQuery, login: login, entries: directory)
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    statusMenu("State", selection: $filters.lifecycle, values: PRFilters.Lifecycle.allCases)
                    statusMenu("Draft", selection: $filters.draft, values: PRFilters.Draft.allCases)
                }
                GridRow {
                    statusMenu("Review", selection: $filters.review, values: PRFilters.Review.allCases)
                    statusMenu("CI", selection: $filters.checks, values: PRFilters.Checks.allCases)
                }
            }
            if !failure.isEmpty { Text(failure).foregroundStyle(.red) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.defaultScrollAnchor(.topLeading)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack {
                Button("Reset") { selectedSet = ""; setName = ""; filters = PRFilters(); authorQuery = ""; reviewerQuery = ""; failure = "" }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Apply filters") {
                    do {
                        filters.authors = try PRFilters.usernames(filters.authors.joined(separator: ","), login: login, authors: true)
                        filters.reviewers = try PRFilters.usernames(filters.reviewers.joined(separator: ","), login: login, authors: false)
                        let activeID = savedSets.first(where: { $0.id == selectedSet && $0.filters.matches(filters) })?.id
                        apply(filters, activeID); dismiss()
                    } catch { failure = error.localizedDescription }
                }.buttonStyle(AppButtonStyle(primary: true)).keyboardShortcut(.defaultAction).disabled(!reviewerQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !authorQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.padding(20).frame(width: 480, height: 600).background(AppTheme.surface).foregroundStyle(AppTheme.text).font(AppTheme.font(13)).buttonStyle(AppButtonStyle()).tint(AppTheme.secondary)
            .overlayPreferenceValue(PickerDropdownPreference.self) { dropdowns in
                GeometryReader { geometry in
                    ForEach(Array(dropdowns.enumerated()), id: \.offset) { _, dropdown in
                        let bounds = geometry[dropdown.bounds]
                        let below = max(0, geometry.size.height - bounds.maxY - 12)
                        let above = max(0, bounds.minY - 12)
                        let opensAbove = below < dropdown.desiredHeight && above > below
                        let height = min(dropdown.desiredHeight, opensAbove ? above : below)
                        dropdown.content(height)
                            .frame(width: bounds.width, height: height)
                            .offset(x: bounds.minX, y: opensAbove ? bounds.minY - height - 4 : bounds.maxY + 4)
                    }
                }
            }
    }
    private func persistSets() {
        SavedFilterPreferences().save(savedSets, account: login, repository: repository)
    }
    private func saveSet() {
        let name = setName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !savedSets.contains(where: { $0.id != selectedSet && $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
            failure = "A filter set with this name already exists."; return
        }
        if let index = savedSets.firstIndex(where: { $0.id == selectedSet }) {
            savedSets[index].name = name; savedSets[index].filters = filters
        } else {
            let saved = SavedFilterSet(name: name, filters: filters)
            savedSets.append(saved); selectedSet = saved.id
        }
        setName = name; failure = ""; persistSets()
    }
    private func statusMenu<Value: Hashable & RawRepresentable>(_ title: String, selection: Binding<Value>, values: [Value]) -> some View where Value.RawValue == String {
        AppSelect(title: title, selection: selection, options: values.map { ($0.rawValue, $0) }, prefix: true)
    }

}
