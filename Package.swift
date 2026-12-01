// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "PRViewer", platforms: [.macOS(.v14)], targets: [.executableTarget(name: "PRViewer", resources: [.process("Resources")])])
