import Foundation

// Cancellation must reach the subprocess; cancelling only its Swift task left gh/git running.
private final class CommandExecution: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var cancelled = false
    func start(_ value: Process) throws {
        try lock.withLock {
            guard !cancelled else { throw CancellationError() }
            try value.run(); process = value
        }
    }
    func stop(cancel: Bool) {
        lock.withLock {
            if cancel { cancelled = true }
            if let process, process.isRunning { process.terminate() }
        }
    }
    func finish() throws {
        try lock.withLock {
            process = nil
            if cancelled { throw CancellationError() }
        }
    }
}
enum Commands {
    static func run(_ executable: String, _ arguments: [String], directory: String? = nil, input: Data? = nil) async throws -> Data {
        let execution = CommandExecution()
        return try await withTaskCancellationHandler {
        try await Task.detached {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            let output = folder.appendingPathComponent("output"), error = folder.appendingPathComponent("error"), stdin = folder.appendingPathComponent("input")
            FileManager.default.createFile(atPath: output.path, contents: nil)
            FileManager.default.createFile(atPath: error.path, contents: nil)
            let out = try FileHandle(forWritingTo: output), err = try FileHandle(forWritingTo: error)
            defer { try? out.close(); try? err.close() }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable); process.arguments = arguments
            if let directory { process.currentDirectoryURL = URL(fileURLWithPath: directory) }
            var environment = ProcessInfo.processInfo.environment
            environment.removeValue(forKey: "GH_DEBUG")
            environment["GH_PROMPT_DISABLED"] = "1"; environment["GIT_TERMINAL_PROMPT"] = "0"; environment["GIT_PAGER"] = "cat"
            process.environment = environment
            process.standardOutput = out; process.standardError = err
            var reader: FileHandle?
            if let input {
                try input.write(to: stdin); reader = try FileHandle(forReadingFrom: stdin); process.standardInput = reader
            } else { process.standardInput = FileHandle.nullDevice }
            defer { try? reader?.close() }
            try execution.start(process)
            let timeout = DispatchWorkItem { execution.stop(cancel: false) }
            DispatchQueue.global().asyncAfter(deadline: .now() + 60, execute: timeout)
            process.waitUntilExit(); timeout.cancel()
            try execution.finish()
            guard process.terminationStatus == 0 else {
                let detail = String(data: (try? Data(contentsOf: error)) ?? Data(), encoding: .utf8) ?? ""
                throw GitHubFailure(message: detail.isEmpty ? "Command failed or timed out. Check GitHub CLI access in Terminal." : String(detail.prefix(1500)))
            }
            return try Data(contentsOf: output)
        }.value
        } onCancel: { execution.stop(cancel: true) }
    }
    static func ghPath(searchPath: String? = nil) throws -> String {
        let directories = (searchPath ?? ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
            + ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin"]
        for directory in directories where directory.hasPrefix("/") {
            let path = URL(fileURLWithPath: directory).appendingPathComponent("gh").path
            if FileManager.default.isExecutableFile(atPath: path) { return path }
        }
        throw GitHubFailure(message: "GitHub CLI was not found. Install gh and sign in using Terminal.")
    }
}
struct LocalRepository: Sendable {
    let path: String
    let name: String
    static func open(_ path: String) async throws -> LocalRepository {
        let root = try await Commands.run("/usr/bin/git", ["rev-parse", "--show-toplevel"], directory: (path as NSString).expandingTildeInPath)
        let canonical = String(decoding: root, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        let data = try await Commands.run("/usr/bin/git", ["remote", "get-url", "origin"], directory: canonical)
        let remote = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return LocalRepository(path: canonical, name: try repositoryName(remote))
    }
    static func repositoryName(_ remote: String) throws -> String {
        let path: String
        if remote.hasPrefix("git@github.com:") { path = String(remote.dropFirst("git@github.com:".count)) }
        else if let url = URL(string: remote), url.host == "github.com", ["https", "ssh"].contains(url.scheme ?? "") { path = String(url.path.dropFirst()) }
        else { throw GitHubFailure(message: "The origin remote must point to a GitHub.com repository.") }
        let name = path.hasSuffix(".git") ? String(path.dropLast(4)) : path
        let pieces = name.split(separator: "/", omittingEmptySubsequences: false)
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.")
        guard pieces.count == 2, pieces.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && $0.unicodeScalars.allSatisfy(allowed.contains) }) else { throw GitHubFailure(message: "Invalid GitHub repository remote.") }
        return name
    }
    func patch(base: String, head: String, file: String) async throws -> String {
        guard [base, head].allSatisfy({ $0.count == 40 && $0.allSatisfy(\.isHexDigit) }) else { throw GitHubFailure(message: "Invalid commit identifier.") }
        let result = try await Commands.run("/usr/bin/git", ["diff", "--no-ext-diff", "--no-textconv", "--no-color", "--unified=3", "\(base)...\(head)", "--", file], directory: path)
        return String(decoding: result, as: UTF8.self)
    }
}
