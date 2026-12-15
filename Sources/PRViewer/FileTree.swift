import SwiftUI

enum FileTreeFilter {
    static func fileExtension(_ path: String) -> String {
        (path as NSString).pathExtension.lowercased()
    }
    static func paths(_ paths: [String], query: String, excludedExtensions: Set<String>) -> [String] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return paths.filter { !excludedExtensions.contains(fileExtension($0)) &&
            (term.isEmpty || $0.localizedCaseInsensitiveContains(term)) }
    }
}

struct FileTreeEntry: Identifiable {
    let id: String
    let name: String
    let depth: Int
    let folder: Bool
    static func rows(paths: [String], collapsed: Set<String>) -> [Self] {
        var folders = Set<String>()
        let files = Set(paths)
        for path in paths {
            let parts = path.split(separator: "/")
            for count in 1..<max(1, parts.count) { folders.insert(parts.prefix(count).joined(separator: "/")) }
        }
        // Build adjacency once. Rescanning every path for each folder was quadratic.
        var childrenByParent: [String: [String]] = [:]
        for path in folders.union(files) {
            let parent = path.lastIndex(of: "/").map { String(path[..<$0]) } ?? ""
            childrenByParent[parent, default: []].append(path)
        }
        for parent in Array(childrenByParent.keys) {
            childrenByParent[parent]?.sort {
                if folders.contains($0) != folders.contains($1) { return folders.contains($0) }
                return $0.localizedStandardCompare($1) == .orderedAscending
            }
        }
        func children(_ parent: String, depth: Int) -> [Self] {
            let prefix = parent.isEmpty ? "" : parent + "/"
            return (childrenByParent[parent] ?? []).flatMap { path -> [Self] in
                let folder = folders.contains(path)
                return [Self(id: path, name: String(path.dropFirst(prefix.count)), depth: depth, folder: folder)] + (folder && !collapsed.contains(path) ? children(path, depth: depth + 1) : [])
            }
        }
        return children("", depth: 0)
    }
}
struct FileReviewProgress: Codable {
    var revisions: [String: Set<String>] = [:]
    static func key(account: String, pr: PullRequest) -> String { "\(account)|\(pr.id)|\(pr.head)" }
    func contains(_ path: String, key: String) -> Bool { revisions[key, default: []].contains(path) }
    mutating func set(_ path: String, reviewed: Bool, key: String) {
        if reviewed { revisions[key, default: []].insert(path) } else { revisions[key]?.remove(path) }
    }
    func nextUnreviewed(after path: String, paths: [String], key: String) -> String? {
        let ordered = FileTreeEntry.rows(paths: paths, collapsed: []).filter { !$0.folder }.map(\.id)
        guard let index = ordered.firstIndex(of: path) else { return nil }
        let following = Array(ordered.dropFirst(index + 1)) + Array(ordered.prefix(index))
        return following.first { !contains($0, key: key) }
    }
    static func testFiles(in paths: [String]) -> [String] {
        paths.filter { path in
            let filename = (path as NSString).lastPathComponent
            return (filename as NSString).deletingPathExtension.hasSuffix("_test") || filename.hasSuffix(".test.ts")
        }
    }
    mutating func toggleTests(in paths: [String], key: String) {
        let tests = Self.testFiles(in: paths)
        let reviewed = !tests.allSatisfy { contains($0, key: key) }
        for path in tests { set(path, reviewed: reviewed, key: key) }
    }
    static func load() -> Self {
        guard let data = UserDefaults.standard.data(forKey: "fileReviewProgress"), let value = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return value
    }
    func save() { if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: "fileReviewProgress") } }
}

struct FolderStateIcon: View {
    let open: Bool
    var body: some View {
        ZStack {
            Path { path in
                path.move(to: CGPoint(x: 1, y: 10))
                path.addLine(to: CGPoint(x: 1, y: 2))
                path.addQuadCurve(to: CGPoint(x: 2, y: 1), control: CGPoint(x: 1, y: 1))
                path.addLine(to: CGPoint(x: 5, y: 1))
                path.addLine(to: CGPoint(x: 7, y: 3))
                path.addLine(to: CGPoint(x: 12, y: 3))
                path.addLine(to: CGPoint(x: 12, y: 10))
                path.closeSubpath()
            }.fill(AppTheme.subtle)
            Path { path in
                path.move(to: CGPoint(x: 1, y: 10))
                path.addLine(to: CGPoint(x: 1, y: 2))
                path.addQuadCurve(to: CGPoint(x: 2, y: 1), control: CGPoint(x: 1, y: 1))
                path.addLine(to: CGPoint(x: 5, y: 1))
                path.addLine(to: CGPoint(x: 7, y: 3))
                path.addLine(to: CGPoint(x: 12, y: 3))
                path.addLine(to: CGPoint(x: 12, y: 10))
                path.closeSubpath()
            }.stroke(AppTheme.secondary, lineWidth: 0.8)
            if open {
                Path { path in
                    path.move(to: CGPoint(x: 1, y: 10))
                    path.addLine(to: CGPoint(x: 3, y: 5))
                    path.addLine(to: CGPoint(x: 14, y: 5))
                    path.addLine(to: CGPoint(x: 12, y: 10))
                    path.closeSubpath()
                }.fill(AppTheme.surface)
                Path { path in
                    path.move(to: CGPoint(x: 1, y: 10))
                    path.addLine(to: CGPoint(x: 3, y: 5))
                    path.addLine(to: CGPoint(x: 14, y: 5))
                    path.addLine(to: CGPoint(x: 12, y: 10))
                    path.closeSubpath()
                }.stroke(AppTheme.secondary, lineWidth: 0.8)
            }
        }.frame(width: 15, height: 12).accessibilityHidden(true)
    }
}

struct ThreadHeightKey: PreferenceKey {
    static let defaultValue: [String: CGFloat] = [:]
    static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) { value.merge(nextValue(), uniquingKeysWith: { _, new in new }) }
}

struct ReviewEyeIcon: View {
    let closed: Bool
    var body: some View {
        Group {
            if closed {
                Path { path in
                    path.move(to: CGPoint(x: 1, y: 4))
                    path.addQuadCurve(to: CGPoint(x: 13, y: 4), control: CGPoint(x: 7, y: 12))
                    path.move(to: CGPoint(x: 3, y: 6)); path.addLine(to: CGPoint(x: 1.5, y: 8))
                    path.move(to: CGPoint(x: 7, y: 8)); path.addLine(to: CGPoint(x: 7, y: 10))
                    path.move(to: CGPoint(x: 11, y: 6)); path.addLine(to: CGPoint(x: 12.5, y: 8))
                }.stroke(style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
            } else {
                Image(systemName: "eye").resizable().scaledToFit()
            }
        }.frame(width: 14, height: 12).accessibilityHidden(true)
    }
}
