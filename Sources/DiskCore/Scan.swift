import Foundation
import NativeFS

public struct Options: Sendable {
    public var hidden = true
    public var depth = 512
    public var excluded: Set<String> = []
    public init() {}
}

public struct ScanInfo: Codable, Sendable {
    public var root: String, volume: String, date: Date
    public var files = 0, folders = 0, errors = 0, skipped = 0, links = 0
    public var logical: Int64 = 0, allocated: Int64 = 0
    public var available: Int64?, capacity: Int64?
    public var duration = 0.0
    public var configuration: String?, projectSizes: [String:Int64]?
    public var categories: [String:Int64] = [:]
}

public struct ProgressInfo: Sendable {
    public var files: Int, folders: Int, logical: Int64, elapsed: Double
}

public final class ScanIndex: @unchecked Sendable {
    public let db: Database
    public let info: ScanInfo
    init(_ db: Database, _ info: ScanInfo) { self.db = db; self.info = info }
}
private struct Folder {
    var id: Int64, kind: Kind
    var logical: Int64 = 0, allocated: Int64 = 0, files: Int64 = 0, folders: Int64 = 0
    mutating func add(_ child: Folder) {
        logical += child.logical; allocated += child.allocated
        files += child.files; folders += child.folders + 1
    }
}

public enum Scanner {
    public static func scan(_ url: URL, options: Options = Options(),
                            checkpoint: () throws -> Void = { try Task.checkCancellation() },
                            progress: (ProgressInfo) -> Void = { _ in }) throws -> ScanIndex {
        let policy = ds_no_downloads()
        guard policy >= 0 else { throw DiskError("Could not disable cloud materialization") }
        defer { ds_restore_policy(policy) }
        let selected = url.path
        var rs = stat()
        guard lstat(selected, &rs) == 0, rs.st_mode & S_IFMT == S_IFDIR, !Policy.cloud(selected),
              rs.st_flags & UInt32(SF_DATALESS) == 0 else { throw DiskError("Unsupported or unavailable scan root") }
        guard let resolved = realpath(selected, nil) else { throw DiskError(String(cString:strerror(errno))) }
        let root = String(cString:resolved)
        free(resolved)
        guard !Policy.cloud(root) else { throw DiskError("Cloud-managed root") }
        guard let walk = ds_walk(root) else { throw DiskError(String(cString: strerror(errno))) }
        defer { fts_close(walk) }
        let db = try Database()
        try db.exec("""
        PRAGMA cache_size=-8192; PRAGMA temp_store=FILE;
        CREATE TABLE item(id INTEGER PRIMARY KEY,parent INTEGER,name TEXT,path TEXT,dir INTEGER,kind TEXT,logical INTEGER,allocated INTEGER,files INTEGER,folders INTEGER,modified INTEGER,dev INTEGER,ino INTEGER,nsec INTEGER,evidence TEXT);
        CREATE TABLE marker(parent INTEGER,tech TEXT, UNIQUE(parent,tech));
        CREATE TABLE issue(path TEXT,reason TEXT);
        BEGIN;
        """)
        let insert = try db.statement("INSERT INTO item VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)")
        let finish = try db.statement("UPDATE item SET logical=?,allocated=?,files=?,folders=? WHERE id=?")
        let marker = try db.statement("INSERT OR IGNORE INTO marker VALUES(?,?)")
        let issue = try db.statement("INSERT INTO issue VALUES(?,?)")
        let resource = try? url.resourceValues(forKeys: [.volumeNameKey,.volumeAvailableCapacityKey,.volumeTotalCapacityKey])
        let start = ProcessInfo.processInfo.systemUptime
        var info = ScanInfo(root: root, volume: resource?.volumeName ?? "—", date: Date())
        info.configuration = String(options.depth)+"|"+String(options.hidden)+"|"+(try JSONEncoder().encode(options.excluded.sorted())).base64EncodedString()
        info.capacity = resource?.volumeTotalCapacity.map(Int64.init)
        info.available = resource?.volumeAvailableCapacity.map(Int64.init)
        var stack = [Folder](), linked = Set<UInt64>(), id: Int64 = 0, ticks = 0, last = start
        let inherited: Kind? = root.split(separator:"/").contains { Policy.sensitive(String($0)) } ? .protected : nil
        func closeFolder() throws {
            let f = stack.removeLast()
            try finish.run([.int(f.logical),.int(f.allocated),.int(f.files),.int(f.folders),.int(f.id)])
            if !stack.isEmpty { stack[stack.count-1].add(f) }
        }
        while true {
            errno = 0
            guard let e = fts_read(walk) else {
                if errno != 0 { throw DiskError(String(cString:strerror(errno))) }
                break
            }
            let entry = e.pointee, level = Int(entry.fts_level)
            ticks += 1
            if ticks % 128 == 1 {
                try checkpoint()
                let now = ProcessInfo.processInfo.systemUptime
                if now-last >= 0.12 {
                    progress(.init(files: info.files, folders: info.folders, logical: info.logical, elapsed: now-start))
                    last = now
                }
            }
            let type = Int32(entry.fts_info)
            if type == FTS_DP { continue }
            while stack.count > level { try closeFolder() }
            let path = String(cString: entry.fts_path)
            let name = (path as NSString).lastPathComponent
            if type == FTS_ERR || type == FTS_DNR || type == FTS_NS {
                info.errors += 1
                if info.errors <= 100 { try issue.run([.text(path),.text(String(cString:strerror(entry.fts_errno)))]) }
                continue
            }
            guard type == FTS_D || type == FTS_F else { info.skipped += 1; continue }
            guard let s = entry.fts_statp?.pointee else { continue }
            let dir = type == FTS_D
            let parentKind = stack.last?.kind ?? inherited
            if level > 0 && (options.excluded.contains(name) || options.excluded.contains(path) || (!options.hidden && name.hasPrefix("."))) ||
                level > options.depth || s.st_dev != rs.st_dev || s.st_flags & UInt32(SF_DATALESS) != 0 || Policy.cloud(path) {
                if dir { fts_set(walk, e, FTS_SKIP) }
                info.skipped += 1
                continue
            }
            if !dir, s.st_nlink > 1, !linked.insert(s.st_ino).inserted { info.links += 1; continue }
            let kind = Policy.classify(name,path:path,directory:dir,parent:parentKind)
            id += 1
            let parentID = stack.last?.id ?? 0
            if let tech = Policy.marker(name), let pk = stack.last?.kind, pk == .other, level > 0 {
                try marker.run([.int(parentID),.text(tech)])
            }
            let logical = dir ? 0 : s.st_size, allocated = dir ? 0 : s.st_blocks * 512
            let evidence = dir ? Policy.evidence(name:name,path:path,kind:kind,parent:parentKind) : ""
            try insert.run([.int(id),.int(parentID),.text(name),.text(path),.int(dir ? 1:0),.text(kind.rawValue),
                            .int(logical),.int(allocated),.int(dir ? 0:1),.int(0),.int(Int64(s.st_mtimespec.tv_sec)),
                            .int(Int64(s.st_dev)),.int(Int64(bitPattern:s.st_ino)),.int(Int64(s.st_mtimespec.tv_nsec)),.text(evidence)])
            if dir {
                stack.append(Folder(id:id,kind:kind))
                info.folders += 1
            } else {
                info.files += 1; info.logical += logical; info.allocated += allocated
                info.categories[kind.rawValue, default:0] += logical
                if !stack.isEmpty {
                    stack[stack.count-1].logical += logical
                    stack[stack.count-1].allocated += allocated
                    stack[stack.count-1].files += 1
                }
            }
        }
        while !stack.isEmpty { try closeFolder() }
        try checkpoint()
        try db.exec("COMMIT; CREATE INDEX children ON item(parent,logical DESC); CREATE INDEX sizes ON item(dir,logical DESC); CREATE INDEX kinds ON item(kind,logical DESC); CREATE INDEX candidates ON item(evidence) WHERE evidence != '';")
        try checkpoint()
        let roots = try db.query("SELECT path,logical FROM item JOIN (SELECT DISTINCT parent FROM marker) m ON item.id=m.parent ORDER BY logical DESC LIMIT 500")
        info.projectSizes = Dictionary(roots.compactMap { r in Int64(r[1]).map { (r[0],$0) } }, uniquingKeysWith:max)
        info.duration = ProcessInfo.processInfo.systemUptime-start
        return ScanIndex(db,info)
    }
}
