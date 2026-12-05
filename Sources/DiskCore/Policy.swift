import Foundation
import NativeFS

public enum Kind: String, CaseIterable, Codable, Sendable {
  case source, documents, media, builds, dependencies, models, caches, protected, other
}

public enum Policy {
  static let markers = [
    "package.json": "Node.js", "Cargo.toml": "Rust", "Package.swift": "Swift",
    "pubspec.yaml": "Flutter", "pyproject.toml": "Python", "requirements.txt": "Python",
    "pom.xml": "Java", "build.gradle": "Java", "build.gradle.kts": "Kotlin",
    "CMakeLists.txt": "C/C++", "Dockerfile": "Docker", "compose.yaml": "Docker",
    "tauri.conf.json": "Tauri", ".git": "Git", "go.mod": "Go", "pnpm-lock.yaml": "pnpm",
    "yarn.lock": "Yarn", "bun.lock": "Bun",
  ]
  static func marker(_ name: String) -> String? {
    if name.hasSuffix(".xcodeproj") { return "Xcode" }
    if name.hasSuffix(".3dsx") { return "3DS Homebrew" }
    if name.hasPrefix("vite.config.") { return "Vite" }
    if name.hasPrefix("next.config.") { return "Next.js / React" }
    return markers[name]
  }
  static func photoLibrary(_ path: String) -> Bool {
    let lower = path.lowercased() + "/"
    return lower.contains(".photoslibrary/") || lower.contains("/library/photos/")
  }
  static func inheritsProtection(_ root: String) -> Bool {
    let prefix = "/System/Volumes/Data"
    let path =
      root == prefix || root.hasPrefix(prefix + "/") ? String(root.dropFirst(prefix.count)) : root
    return path.split(separator: "/").contains { sensitive(String($0)) }
  }
  static func cloud(_ path: String) -> Bool {
    let p = path.lowercased() + "/"
    return p.contains("/library/cloudstorage/") || p.contains("/library/mobile documents/")
      || path.hasSuffix(".icloud")
  }
  static func sensitive(_ component: String) -> Bool {
    let n = component.lowercased()
    return [
      ".app", ".photoslibrary", ".musiclibrary", ".framework", ".bundle", ".xpc", ".appex", ".sdk",
      ".keychain-db", ".pem", ".p12", ".pfx", ".kdbx", ".mobileprovision", ".sqlite", ".db",
      ".backupbundle", ".sparsebundle", ".xcarchive", ".simruntime",
    ].contains(where: n.hasSuffix)
      || [
        ".git", ".ssh", ".gnupg", ".aws", ".codex", ".vscode", "extensions", "keychains",
        "backups.backupdb", "backups", "cellar", "coresimulator", "runtimes", "ms-playwright",
        "sessions", "application support", "system", "music", "pictures", "poshodev-privacy-guard",
        "id_rsa", "id_ed25519", "credentials", "login data",
      ].contains(n) || n.hasPrefix(".env")
  }
  static func classify(_ name: String, path: String, directory: Bool, parent: Kind?) -> Kind {
    if parent == .protected || sensitive(name) { return .protected }
    if parent == .models { return .models }
    let n = name.lowercased()
    let ext = (n as NSString).pathExtension
    if ["gguf", "safetensors", "ggml", "onnx", "mlmodel", "mlmodelc"].contains(ext)
      || path.contains("/.ollama/models/blobs/")
      || (path.contains("/huggingface/hub/models--") && path.contains("/blobs/"))
    {
      return .models
    }
    if let parent, [.builds, .dependencies, .caches].contains(parent) { return parent }
    if directory {
      if ["node_modules", ".venv", "site-packages"].contains(n) { return .dependencies }
      if path.hasSuffix("/Library/Developer/Xcode/DerivedData") { return .caches }
      if ["dist", "target", "build", ".build", ".next", "deriveddata", "__pycache__"].contains(n) {
        return .builds
      }
      if (path.lowercased().contains("/library/caches/") || path.contains("/.cache/"))
        && [
          "npm", "pip", "uv", "yarn", "pnpm", "homebrew", "electron", "cargo", "codex", "node-gyp",
        ].contains(n)
      {
        return .caches
      }
      if path.hasSuffix("/.npm/_cacache") || path.hasSuffix("/.cargo/registry/cache") {
        return .caches
      }
      return .other
    }
    if [
      "swift", "py", "js", "jsx", "ts", "tsx", "rs", "c", "cpp", "h", "hpp", "m", "java", "kt",
      "css", "html", "json", "toml", "yaml", "yml", "sh",
    ].contains(ext) {
      return .source
    }
    if ["jpg", "jpeg", "png", "heic", "mov", "mp4", "wav", "mp3", "gif", "webp", "icns"].contains(
      ext)
    {
      return .media
    }
    if ["pdf", "md", "txt", "docx", "xlsx", "pages", "epub", "csv"].contains(ext) {
      return .documents
    }
    return .other
  }
  // A conventional CPython cache with its corresponding source still present.
  // Used only for review. A filename or a cache directory alone is insufficient.
  static func bytecodeEvidence(name: String, path: String, kind: Kind, manifest: String) -> String {
    guard kind == .builds, !manifest.isEmpty, name.hasSuffix(".pyc"),
      let dot = name.range(of: ".cpython-"), dot.lowerBound != name.startIndex
    else { return "" }
    let cache = URL(fileURLWithPath: path).deletingLastPathComponent()
    guard cache.lastPathComponent == "__pycache__" else { return "" }
    let source = cache.deletingLastPathComponent().appendingPathComponent(
      String(name[..<dot.lowerBound]) + ".py")
    var s = stat()
    guard lstat(source.path, &s) == 0, s.st_mode & S_IFMT == S_IFREG else { return "" }
    let fd = ds_hash_open(path)
    guard fd >= 0 else { return "" }
    defer { close(fd) }
    var metadata = stat()
    guard fstat(fd, &metadata) == 0, metadata.st_mode & S_IFMT == S_IFREG, metadata.st_size > 16
    else { return "" }
    var header = [UInt8](repeating: 0, count: 16)
    guard read(fd, &header, 16) == 16, header[2] == 13, header[3] == 10 else { return "" }
    func uint32(_ i: Int) -> UInt32 {
      (0..<4).reduce(0) { $0 | (UInt32(header[i + $1]) << UInt32(8 * $1)) }
    }
    guard uint32(4) == 0, uint32(8) == UInt32(truncatingIfNeeded: s.st_mtimespec.tv_sec),
      uint32(12) == UInt32(truncatingIfNeeded: s.st_size)
    else { return "" }
    return "cpython-source"
  }
  static func evidence(name: String, path: String, kind: Kind, parent: Kind?) -> String {
    guard parent != kind else { return "" }
    if kind == .caches { return "cache-location" }
    guard [.builds, .dependencies].contains(kind) else { return "" }
    let markers: [String]
    switch name {
    case "node_modules", ".next", "dist": markers = ["package.json"]
    case ".build": markers = ["Package.swift"]
    case "target": markers = ["Cargo.toml", "pom.xml"]
    case ".venv", "__pycache__": markers = ["pyproject.toml", "requirements.txt"]
    case "build": markers = ["CMakeLists.txt", "build.gradle", "pubspec.yaml"]
    default: markers = []
    }
    let base = URL(fileURLWithPath: path).deletingLastPathComponent()
    for m in markers {
      var s = stat()
      if lstat(base.appendingPathComponent(m).path, &s) == 0, s.st_mode & S_IFMT == S_IFREG {
        return m
      }
    }
    return ""
  }
}
