import Foundation

public enum Kind: String, CaseIterable, Codable, Sendable {
    case source, documents, media, builds, dependencies, models, caches, protected, other
}

public enum Policy {
    static let markers = ["package.json":"Node.js", "Cargo.toml":"Rust", "Package.swift":"Swift", "pubspec.yaml":"Flutter", "pyproject.toml":"Python","requirements.txt":"Python","pom.xml":"Java","build.gradle":"Java","build.gradle.kts":"Kotlin","CMakeLists.txt":"C/C++","Dockerfile":"Docker","compose.yaml":"Docker","tauri.conf.json":"Tauri",".git":"Git","go.mod":"Go","pnpm-lock.yaml":"pnpm","yarn.lock":"Yarn","bun.lock":"Bun"]
    static func marker(_ name: String) -> String? {
        if name.hasSuffix(".xcodeproj") { return "Xcode" }
        if name.hasSuffix(".3dsx") { return "3DS Homebrew" }
        if name.hasPrefix("vite.config.") { return "Vite" }
        if name.hasPrefix("next.config.") { return "Next.js / React" }
        return markers[name]
    }
    static func cloud(_ path: String) -> Bool {
        let p = path.lowercased() + "/"
        return p.contains("/library/cloudstorage/") || p.contains("/library/mobile documents/") || path.hasSuffix(".icloud")
    }
    static func sensitive(_ component: String) -> Bool {
        let n = component.lowercased()
        return [".app",".photoslibrary",".musiclibrary",".framework",".bundle",".xpc",".appex",".sdk",".keychain-db",".sqlite",".db",".backupbundle",".sparsebundle",".xcarchive",".simruntime"].contains(where: n.hasSuffix) ||
        [".git",".ssh",".gnupg",".aws",".codex",".vscode","extensions","keychains","backups.backupdb","backups","cellar","coresimulator","runtimes","ms-playwright","sessions","application support","system","music","pictures","poshodev-privacy-guard"].contains(n) || n.hasPrefix(".env")
    }
    static func classify(_ name: String, path: String, directory: Bool, parent: Kind?) -> Kind {
        if parent == .protected || sensitive(name) { return .protected }
        if parent == .models { return .models }
        let n = name.lowercased(), ext = (n as NSString).pathExtension
        if ["gguf","safetensors","ggml","onnx","mlmodel","mlmodelc"].contains(ext) || path.contains("/.ollama/models/blobs/") || path.contains("/huggingface/hub/models--") { return .models }
        if let parent, [.builds,.dependencies,.caches].contains(parent) { return parent }
        if directory {
            if ["node_modules",".venv","site-packages"].contains(n) { return .dependencies }
            if ["dist","target","build",".build",".next","deriveddata","__pycache__"].contains(n) { return .builds }
            if (path.lowercased().contains("/library/caches/") || path.contains("/.cache/")) &&
                ["npm","pip","uv","yarn","pnpm","homebrew","electron","cargo","codex","node-gyp"].contains(n) { return .caches }
            if path.hasSuffix("/.npm/_cacache") || path.hasSuffix("/.cargo/registry/cache") { return .caches }
            return .other
        }
        if ["swift","py","js","jsx","ts","tsx","rs","c","cpp","h","hpp","m","java","kt","css","html","json","toml","yaml","yml","sh"].contains(ext) { return .source }
        if ["jpg","jpeg","png","heic","mov","mp4","wav","mp3","gif","webp","icns"].contains(ext) { return .media }
        if ["pdf","md","txt","docx","xlsx","pages","epub","csv"].contains(ext) { return .documents }
        return .other
    }
    static func evidence(name: String, path: String, kind: Kind, parent: Kind?) -> String {
        guard parent != kind else { return "" }
        if kind == .caches { return "cache-location" }
        guard [.builds,.dependencies].contains(kind) else { return "" }
        let markers: [String]
        switch name {
        case "node_modules",".next","dist": markers = ["package.json"]
        case ".build": markers = ["Package.swift"]
        case "target": markers = ["Cargo.toml","pom.xml"]
        case ".venv","__pycache__": markers = ["pyproject.toml","requirements.txt"]
        case "build": markers = ["CMakeLists.txt","build.gradle","pubspec.yaml"]
        default: markers = []
        }
        let base = URL(fileURLWithPath: path).deletingLastPathComponent()
        for m in markers {
            var s = stat()
            if lstat(base.appendingPathComponent(m).path, &s) == 0, s.st_mode & S_IFMT == S_IFREG { return m }
        }
        return ""
    }
}
