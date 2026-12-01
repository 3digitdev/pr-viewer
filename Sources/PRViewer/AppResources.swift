import Foundation

/// Resolve shipped resources without SwiftPM's fatal, machine-specific build fallback.
enum AppResources {
    static func url(_ name: String, extension ext: String, bundle: Bundle = .main) -> URL? {
        let filename = name + "." + ext
        var roots = [bundle.resourceURL, bundle.bundleURL.appendingPathComponent("PRViewer_PRViewer.bundle"), bundle.resourceURL?.appendingPathComponent("PRViewer_PRViewer.bundle")].compactMap { $0 }
        if let executable = bundle.executableURL { roots.append(executable.deletingLastPathComponent().appendingPathComponent("PRViewer_PRViewer.bundle")) }
        return roots.map { $0.appendingPathComponent(filename) }.first { FileManager.default.isReadableFile(atPath: $0.path) }
    }
}
