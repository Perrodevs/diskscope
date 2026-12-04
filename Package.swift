// swift-tools-version: 5.10
import PackageDescription

let package = Package(
  name: "DiskScope", platforms: [.macOS(.v14)],
  products: [
    .executable(name: "DiskScope", targets: ["DiskScope"]),
    .executable(name: "diskbench", targets: ["DiskBench"]),
  ],
  targets: [
    .target(name: "NativeFS", linkerSettings: [.linkedLibrary("sqlite3")]),
    .target(name: "DiskCore", dependencies: ["NativeFS"]),
    .executableTarget(name: "DiskScope", dependencies: ["DiskCore"]),
    .executableTarget(name: "DiskBench", dependencies: ["DiskCore"]),
    .testTarget(name: "DiskCoreTests", dependencies: ["DiskCore"]),
  ])
