import SwiftUI

struct CILogDocument: Sendable {
    struct Line: Identifiable, Sendable {
        let id: Int
        let timestamp: String?
        let text: String
        var group: Bool { text.hasPrefix("##[group]") }
        var endGroup: Bool { text.hasPrefix("##[endgroup]") }
        var isError: Bool { text.hasPrefix("##[error]") || text.hasPrefix("Error:") }
        var display: String { text.replacingOccurrences(of: "##[group]", with: "").replacingOccurrences(of: "##[error]", with: "Error: ").replacingOccurrences(of: "##[warning]", with: "Warning: ") }
    }
    let lines: [Line]
    let truncated: Bool
    init(_ raw: String, truncated: Bool = false) {
        self.truncated = truncated
        let ansi = try! NSRegularExpression(pattern: "\u{001B}\\[[0-?]*[ -/]*[@-~]|\u{001B}\\][^\u{0007}\u{001B}]*(?:\u{0007}|\u{001B}\\\\)")
        let clean = ansi.stringByReplacingMatches(in: raw, range: NSRange(raw.startIndex..., in: raw), withTemplate: "").replacingOccurrences(of: "\u{FEFF}", with: "")
        lines = clean.components(separatedBy: .newlines).enumerated().map { offset, raw in
            if let space = raw.firstIndex(of: " "), raw.prefix(4).allSatisfy(\.isNumber), raw.contains("T"), raw[..<space].hasSuffix("Z") {
                return Line(id: offset + 1, timestamp: String(raw.prefix(19)), text: String(raw[raw.index(after: space)...]).replacingOccurrences(of: "\r", with: ""))
            }
            return Line(id: offset + 1, timestamp: nil, text: raw.replacingOccurrences(of: "\r", with: ""))
        }
    }
    func output(for step: ManagedJob.Step) -> [Line] {
        guard let start = step.started_at, let end = step.completed_at else { return [] }
        let from = String(start.prefix(19)), to = String(end.prefix(19))
        return lines.filter { line in line.timestamp.map { $0 >= from && $0 <= to } ?? false }
    }
    static func visible(_ lines: [Line], expanded: Set<Int>, search: String) -> [(line: Line, depth: Int)] {
        var result: [(Line, Int)] = [], stack: [Bool] = [], hidden = 0
        for line in lines {
            if line.endGroup { if let open = stack.popLast(), !open { hidden -= 1 }; continue }
            let visible = hidden == 0
            if !search.isEmpty {
                if line.display.localizedCaseInsensitiveContains(search) { result.append((line, stack.count)) }
            } else if visible { result.append((line, stack.count)) }
            if line.group { let open = expanded.contains(line.id); stack.append(open); if !open { hidden += 1 } }
        }
        return result
    }
}

extension GitHubClient {
    func managedJobLog(repository: String, job: Int) async throws -> (String, Bool) {
        let path = "/repos/\(repository)/actions/jobs/\(job)/logs"
        let data: Data
        if let directory = cliDirectory {
            do { data = try await Commands.run(try Commands.ghPath(), ["api", "--allow-escape-sequences", path], directory: directory) }
            catch {
                guard error.localizedDescription.contains("unknown flag") else { throw error }
                data = try await Commands.run(try Commands.ghPath(), ["api", path], directory: directory)
            }
        } else {
            var request = URLRequest(url: URL(string: "https://api.github.com" + path)!)
            request.timeoutInterval = 60
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            let (found, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw GitHubFailure(message: "Job logs unavailable (HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0))")
            }
            data = found
        }
        // Bound rendering cost while retaining the failure at the end of large logs.
        let limit = 4 * 1024 * 1024
        if data.count > limit {
            let head = String(decoding: data.prefix(limit / 2), as: UTF8.self)
            let tail = String(decoding: data.suffix(limit / 2), as: UTF8.self)
            return (head + "\n… Middle of large job log omitted; open GitHub for the complete output …\n" + tail, true)
        }
        return (String(decoding: data, as: UTF8.self), false)
    }
}

@MainActor @Observable final class CIJobLogs {
    @MainActor @Observable final class Entry {
        var job: ManagedJob?
        var document: CILogDocument?
        var metadataLoading = false
        var loading = false
        var error = ""
        var logError = ""
    }
    private var entries: [Int: Entry] = [:]
    private var tasks: [String: Task<Void, Never>] = [:]
    private(set) var revision = UUID()
    func clear() {
        revision = UUID(); tasks.values.forEach { $0.cancel() }; tasks = [:]; entries = [:]
    }
    func entry(_ id: Int) -> Entry {
        if let entry = entries[id] { return entry }
        let result = Entry(); entries[id] = result; return result
    }
    static func jobID(_ raw: String?, repository: String) -> Int? {
        guard let raw, let url = URL(string: raw), url.host == "github.com" else { return nil }
        let parts = url.path.split(separator: "/").map(String.init)
        guard parts.count == 7, (parts[0] + "/" + parts[1]).lowercased() == repository.lowercased(), parts[2] == "actions", parts[3] == "runs", parts[5] == "job" else { return nil }
        guard let id = Int(parts[6]), id > 0 else { return nil }; return id
    }
    func prepare(_ id: Int, supplied: ManagedJob?, repository: String, client: GitHubClient) async {
        let state = entry(id)
        if let supplied { state.job = supplied; return }
        if state.job != nil { return }
        let key = "metadata|\(id)"
        if let task = tasks[key] { await task.value; return }
        let token = revision
        state.metadataLoading = true; state.error = ""
        let task = Task {
            defer { if revision == token { state.metadataLoading = false; tasks[key] = nil } }
            do {
                let job: ManagedJob = try await client.request("/repos/\(repository)/actions/jobs/\(id)")
                guard revision == token, !Task.isCancelled else { return }
                state.job = job
            } catch { if revision == token, !Task.isCancelled { state.error = error.localizedDescription } }
        }
        tasks[key] = task; await task.value
    }
    func load(_ id: Int, repository: String, client: GitHubClient) async {
        let state = entry(id), key = "logs|\(id)"
        if state.document != nil { return }
        if let task = tasks[key] { await task.value; return }
        let token = revision
        state.loading = true; state.logError = ""
        let task = Task {
            defer { if revision == token { state.loading = false; tasks[key] = nil } }
            do {
                let (raw, clipped) = try await client.managedJobLog(repository: repository, job: id)
                let parsed = await Task.detached(priority: .utility) { CILogDocument(raw, truncated: clipped) }.value
                guard revision == token, !Task.isCancelled else { return }
                state.document = parsed
            } catch {
                guard revision == token, !Task.isCancelled else { return }
                let message = error.localizedDescription
                state.logError = message.contains("404") || message.contains("410") ? "Logs have expired or aren’t available from GitHub yet." : "Couldn’t load job logs: " + message
            }
        }
        tasks[key] = task; await task.value
    }
}
