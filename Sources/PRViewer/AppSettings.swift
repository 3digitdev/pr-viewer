import SwiftUI
import AppKit

enum TextArea: String, CaseIterable, Codable, Identifiable {
    case description, diff, tree, pullRequests, ci, stack
    var id: String { rawValue }
    var title: String {
        switch self {
        case .description: "Description"
        case .diff: "Diff"
        case .tree: "File tree"
        case .pullRequests: "PR lists"
        case .ci: "CI"
        case .stack: "Stack"
        }
    }
    var defaultSize: Double { self == .description ? 15 : self == .tree || self == .diff ? 12 : 13 }
}
struct TextStyle: Codable, Equatable {
    var size: Double
    var family = ""
    func nsFont(weight: NSFont.Weight = .regular) -> NSFont {
        if !family.isEmpty, let font = NSFontManager.shared.font(withFamily: family, traits: [], weight: weight == .semibold ? 9 : 5, size: size) { return font }
        return NSFont.systemFont(ofSize: size, weight: weight)
    }
    var cssFamily: String { family.isEmpty ? "-apple-system" : "'" + family.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'").replacingOccurrences(of: "<", with: "\\3c ").replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ") + "',-apple-system" }
}
struct AppSettingsValue: Codable, Equatable {
    var text: [String: TextStyle] = [:]
    var reviewDecision = "APPROVE"
    var commentImmediately = false
    var tabSize = 2
    var autoDetectIndentation = false
    init() {}
    enum CodingKeys: String, CodingKey { case text, reviewDecision, commentImmediately, tabSize, autoDetectIndentation }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        text = try values.decodeIfPresent([String: TextStyle].self, forKey: .text) ?? [:]
        reviewDecision = try values.decodeIfPresent(String.self, forKey: .reviewDecision) ?? "APPROVE"
        commentImmediately = try values.decodeIfPresent(Bool.self, forKey: .commentImmediately) ?? false
        tabSize = try values.decodeIfPresent(Int.self, forKey: .tabSize) ?? 2
        autoDetectIndentation = try values.decodeIfPresent(Bool.self, forKey: .autoDetectIndentation) ?? false
    }
    var validTabSize: Int { min(8, max(1, tabSize)) }
    func indentation(for file: ChangedFile?) -> Int {
        if autoDetectIndentation, let file, let guess = Indentation.guess(lines: file.lines) { return guess }
        return validTabSize
    }
    func style(_ area: TextArea) -> TextStyle {
        var style = text[area.rawValue] ?? TextStyle(size: area.defaultSize)
        style.size = style.size.isFinite ? min(26, max(10, style.size)) : area.defaultSize
        return style
    }
    var validReviewDecision: String { ["APPROVE", "COMMENT", "REQUEST_CHANGES"].contains(reviewDecision) ? reviewDecision : "APPROVE" }
}
@MainActor @Observable final class AppPreferences {
    static let shared = AppPreferences()
    var value: AppSettingsValue { didSet { if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: "appSettings.v1") } } }
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        value = defaults.data(forKey: "appSettings.v1").flatMap { try? JSONDecoder().decode(AppSettingsValue.self, from: $0) } ?? AppSettingsValue()
    }
    func reset() { value = AppSettingsValue() }
    func setStyle(_ style: TextStyle, area: TextArea) { value.text[area.rawValue] = style }
}
@MainActor enum TextAppearance {
    static func font(_ area: TextArea, offset: Double = 0, weight: Font.Weight = .regular) -> Font {
        var style = AppPreferences.shared.value.style(area)
        style.size = max(10, style.size + offset)
        let nativeWeight: NSFont.Weight = weight == .semibold ? .semibold : weight == .medium ? .medium : .regular
        return Font(area == .diff && style.family.isEmpty ? NSFont.monospacedSystemFont(ofSize: style.size, weight: nativeWeight) : style.nsFont(weight: nativeWeight))
    }
}
@MainActor @Observable final class SettingsRepository {
    static let shared = SettingsRepository()
    var account = ""
    var repository = ""
    var revision = 0
    var savedFilters: [SavedFilterSet] { let _ = revision; return SavedFilterPreferences().load(account: account, repository: repository) }
}
struct DefaultFilterPreferences {
    var defaults: UserDefaults = .standard
    func key(account: String, repository: String) -> String { FilterPreferences(defaults: defaults).key(account: account, repository: repository) + ".defaultSet" }
    func selection(account: String, repository: String) -> String { defaults.string(forKey: key(account: account, repository: repository)) ?? "last" }
    func save(_ id: String, account: String, repository: String) { defaults.set(id, forKey: key(account: account, repository: repository)) }
    func resolve(account: String, repository: String) -> (PRFilters, String?) {
        let selection = selection(account: account, repository: repository)
        if selection == "none" { return (PRFilters(), nil) }
        if let saved = SavedFilterPreferences(defaults: defaults).load(account: account, repository: repository).first(where: { $0.id == selection }) { return (saved.filters, saved.id) }
        let previous = FilterPreferences(defaults: defaults)
        return (previous.load(account: account, repository: repository), previous.activeSetID(account: account, repository: repository))
    }
}
struct AppSettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings().clipped().tabItem { Label("General", systemImage: "gearshape") }
            TypographySettings().clipped().tabItem { Label("Fonts", systemImage: "textformat.size") }
            AppearanceSettings().clipped().tabItem { Label("Appearance", systemImage: "circle.lefthalf.filled") }
            LinkRoutingSettings().clipped().tabItem { Label("Links", systemImage: "link") }
        }.frame(width: 650, height: 560).background(AppTheme.surface).appAppearance()
            .background(SettingsWindowSurface())
    }
}
private struct GeneralSettings: View {
    @Bindable private var preferences = AppPreferences.shared
    @Bindable private var context = SettingsRepository.shared
    @State private var defaultFilter = "last"
    var body: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 20) {
            SettingsSection("Review defaults") {
                Picker("Finish Review decision", selection: $preferences.value.reviewDecision) {
                    Text("Approve").tag("APPROVE"); Text("Comment").tag("COMMENT"); Text("Request changes").tag("REQUEST_CHANGES")
                }
                Picker("Primary comment button", selection: $preferences.value.commentImmediately) {
                    Text("Add to Review").tag(false); Text("Comment Now").tag(true)
                }
                Text("These defaults never submit anything automatically.").font(.callout).foregroundStyle(AppTheme.secondary)
            }
            SettingsSection("Code indentation") {
                HStack {
                    Text("Tab size")
                    TextField("2", value: Binding(get: { preferences.value.validTabSize }, set: { preferences.value.tabSize = min(8, max(1, $0)) }), format: .number.grouping(.never))
                        .frame(width: 52).multilineTextAlignment(.trailing)
                        .accessibilityLabel("Tab size")
                    Text("spaces").foregroundStyle(AppTheme.secondary)
                }
                Toggle("Auto-detect indentation from diffs", isOn: $preferences.value.autoDetectIndentation)
                Text("Attempt to auto-detect tab size from diffs; fall back to this setting otherwise")
                    .font(.callout).foregroundStyle(AppTheme.secondary)
            }
            SettingsSection("Default filter") {
                if context.account.isEmpty || context.repository.isEmpty {
                    Text("Open a repository to choose its default filter.").foregroundStyle(AppTheme.secondary)
                } else {
                    Text(context.repository + " · " + context.account).foregroundStyle(AppTheme.secondary)
                    Picker("On opening this repository", selection: $defaultFilter) {
                        Text("Last used filter").tag("last")
                        Text("No filter").tag("none")
                        ForEach(context.savedFilters) { saved in Text(saved.name).tag(saved.id) }
                    }
                    Text("Saved separately for each account and repository. Applies the next time the repository opens.").font(.callout).foregroundStyle(AppTheme.secondary)
                }
            }
            Button("Reset Review Defaults") { preferences.value.reviewDecision = "APPROVE"; preferences.value.commentImmediately = false; defaultFilter = "last" }
        }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
        }.background(AppTheme.surface)
            .onAppear { context.revision += 1; loadFilter() }.onChange(of: context.repository) { _, _ in loadFilter() }.onChange(of: context.account) { _, _ in loadFilter() }
            .onChange(of: defaultFilter) { _, value in
                guard !context.account.isEmpty, !context.repository.isEmpty else { return }
                DefaultFilterPreferences().save(value, account: context.account, repository: context.repository)
            }
    }
    func loadFilter() {
        let saved = DefaultFilterPreferences().selection(account: context.account, repository: context.repository)
        defaultFilter = ["last", "none"].contains(saved) || context.savedFilters.contains(where: { $0.id == saved }) ? saved : "last"
    }
}
private struct TypographySettings: View {
    @Bindable private var preferences = AppPreferences.shared
    private let families = NSFontManager.shared.availableFontFamilies.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    var body: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(TextArea.allCases) { area in
                SettingsSection(area.title) {
                    HStack {
                        Picker(area.title + " font", selection: Binding(get: { preferences.value.style(area).family }, set: { family in var style = preferences.value.style(area); style.family = family; preferences.setStyle(style, area: area) })) {
                            Text(area == .diff ? "System Monospaced" : "System").tag("")
                            ForEach(families, id: \.self) { Text($0).tag($0) }
                        }
                        Stepper(value: Binding(get: { preferences.value.style(area).size }, set: { size in var style = preferences.value.style(area); style.size = size; preferences.setStyle(style, area: area) }), in: 10...26, step: 1) {
                            Text("\(Int(preferences.value.style(area).size)) pt").monospacedDigit().frame(width: 42)
                        }.frame(width: 105).accessibilityLabel(area.title + " font size")
                    }
                    Text("The quick brown fox jumps over the lazy dog. +123 −45").font(TextAppearance.font(area))
                }
            }
            Button("Reset Fonts to Defaults") { preferences.value.text = [:] }
        }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
        }.background(AppTheme.surface)
    }
}
private struct AppearanceSettings: View {
    @AppStorage("appAppearance") private var appearance = "dark"
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Application appearance", selection: $appearance) {
                    Text("Light").tag("light"); Text("Dark").tag("dark"); Text("System").tag("system")
                }.pickerStyle(.segmented).padding(.horizontal, 24).padding(.top, 24)
                Divider().padding(.horizontal, 24)
                EditorSyntaxThemePicker(embedded: true)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) { self.title = title; self.content = content }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(AppTheme.font(13, weight: .semibold)).foregroundStyle(AppTheme.secondary)
            VStack(alignment: .leading, spacing: 14, content: content)
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(AppTheme.subtle, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(AppTheme.divider, lineWidth: 0.75))
        }
    }
}
private struct SettingsWindowSurface: NSViewRepresentable {
    func makeNSView(context: Context) -> SurfaceView { SurfaceView() }
    func updateNSView(_ view: SurfaceView, context: Context) { view.apply() }
    final class SurfaceView: NSView {
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); apply() }
        func apply() { window?.backgroundColor = NSColor(AppTheme.surface); window?.titlebarAppearsTransparent = false }
    }
}
