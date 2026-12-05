import CryptoKit
import Foundation
import NativeFS

public struct DuplicateGroup: Sendable, Identifiable {
  public var id: String, members: [Entry]
  public var redundant: Int64 { (members.first?.logical ?? 0) * Int64(max(0, members.count - 1)) }
}
public struct DuplicateResult: Sendable {
  public var groups = [DuplicateGroup](), failures = 0
}
extension ScanIndex {
  /// Repeat checks on the opened descriptor before and after hashing, including nanoseconds.
  private func hash(_ e: Entry, identity: [String], partial: Bool) throws -> String {
    var s = stat()
    func matches() -> Bool {
      s.st_mode & S_IFMT == S_IFREG && s.st_flags & UInt32(SF_DATALESS) == 0
        && String(s.st_dev) == identity[0] && String(Int64(bitPattern: s.st_ino)) == identity[1]
        && s.st_size == e.logical && String(s.st_mtimespec.tv_sec) == identity[2]
        && String(s.st_mtimespec.tv_nsec) == identity[3]
    }
    guard lstat(e.path, &s) == 0, matches() else { throw DiskError("Changed") }
    let fd = ds_hash_open(e.path)
    guard fd >= 0 else { throw DiskError("Unavailable") }
    let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    defer { try? file.close() }
    guard fstat(fd, &s) == 0, matches() else { throw DiskError("Changed") }
    var digest = SHA256()
    if partial {
      digest.update(data: try file.read(upToCount: 65536) ?? Data())
      if e.logical > 65536 {
        try file.seek(toOffset: UInt64(e.logical - 65536))
        digest.update(data: try file.read(upToCount: 65536) ?? Data())
      }
    } else {
      var count: Int64 = 0
      while let chunk = try file.read(upToCount: 1 << 20), !chunk.isEmpty {
        try Task.checkCancellation()
        digest.update(data: chunk)
        count += Int64(chunk.count)
      }
      guard count == e.logical else { throw DiskError("Short read") }
    }
    guard fstat(fd, &s) == 0, matches(), lstat(e.path, &s) == 0, matches() else {
      throw DiskError("Changed")
    }
    return digest.finalize().map { String(format: "%02x", $0) }.joined()
  }
  public func duplicates() throws -> DuplicateResult {
    let prior = ds_no_downloads()
    guard prior >= 0 else { throw DiskError("Cloud policy unavailable") }
    defer { ds_restore_policy(prior) }
    var result = DuplicateResult()
    let sizes = try db.statement(
      "SELECT logical FROM item WHERE dir=0 AND logical>0 AND kind!='protected' GROUP BY logical HAVING count(*)>1 ORDER BY logical DESC"
    )
    while try sizes.next() {
      try Task.checkCancellation()
      let size = Int64(sizes.text(0))!
      let files = try db.statement(
        "SELECT id,dev,ino,modified,nsec FROM item WHERE dir=0 AND logical=? AND kind!='protected'")
      try files.bind([.int(size)])
      // Spill partial digests to a temporary SQLite table rather than retaining one group per file.
      let buckets = try Database()
      try buckets.exec(
        "CREATE TABLE partial(hash TEXT,id INTEGER,dev TEXT,ino TEXT,sec TEXT,nsec TEXT); BEGIN")
      let add = try buckets.statement("INSERT INTO partial VALUES(?,?,?,?,?,?)")
      while try files.next() {
        try Task.checkCancellation()
        let id = Int64(files.text(0))!
        let identity = (1...4).map { files.text(Int32($0)) }
        guard let e = try entry(id) else { continue }
        do {
          let h = try autoreleasepool { try hash(e, identity: identity, partial: true) }
          try add.run([.text(h), .int(id)] + identity.map(Value.text))
        } catch is CancellationError { throw CancellationError() } catch { result.failures += 1 }
      }
      try buckets.exec("COMMIT; CREATE INDEX digest ON partial(hash)")
      let hashes = try buckets.statement("SELECT hash FROM partial GROUP BY hash HAVING count(*)>1")
      while try hashes.next() {
        var exact = [String: [Entry]]()
        let matches = try buckets.statement("SELECT id,dev,ino,sec,nsec FROM partial WHERE hash=?")
        try matches.bind([.text(hashes.text(0))])
        while try matches.next() {
          try Task.checkCancellation()
          guard let e = try entry(Int64(matches.text(0))!) else { continue }
          do {
            let h = try autoreleasepool {
              try hash(e, identity: (1...4).map { matches.text(Int32($0)) }, partial: false)
            }
            exact[h, default: []].append(e)
          } catch is CancellationError { throw CancellationError() } catch { result.failures += 1 }
        }
        for (h, entries) in exact where entries.count > 1 {
          result.groups.append(.init(id: h, members: entries))
        }
      }
    }
    result.groups.sort { $0.redundant > $1.redundant }
    return result
  }
  public func projectBreakdown(_ e: Entry) throws -> [[String]] {
    try db.query(
      """
      WITH RECURSIVE owned(id) AS (
        VALUES(?) UNION ALL SELECT i.id FROM item i JOIN owned o ON i.parent=o.id
        WHERE NOT EXISTS(SELECT 1 FROM marker m WHERE m.parent=i.id)
      ) SELECT kind,sum(logical) FROM item JOIN owned USING(id) WHERE dir=0 GROUP BY kind ORDER BY sum(logical) DESC
      """, [.int(e.id)])
  }
  public func unchanged(_ e: Entry) throws -> Bool {
    let r = try db.query("SELECT dev,ino,modified,nsec FROM item WHERE id=?", [.int(e.id)])
    guard let identity = r.first else { return false }
    var s = stat()
    guard lstat(e.path, &s) == 0, s.st_mode & S_IFMT == (e.dir ? S_IFDIR : S_IFREG),
      s.st_flags & UInt32(SF_DATALESS) == 0
    else { return false }
    return String(s.st_dev) == identity[0] && String(Int64(bitPattern: s.st_ino)) == identity[1]
      && String(s.st_mtimespec.tv_sec) == identity[2]
      && String(s.st_mtimespec.tv_nsec) == identity[3] && (e.dir || e.logical == s.st_size)
  }
}
public struct Worktree: Identifiable, Sendable {
  public var id: String { path }
  public var path: String, head: String, branch: String, main: String
  public var detached: Bool, locked: Bool
}
public enum GitInventory {
  private static func output(_ path: String, _ arguments: [String]) throws -> Data {
    let p = Process()
    let pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
    p.arguments =
      [
        "--no-optional-locks", "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", "-C",
        path,
      ] + arguments
    p.environment = [
      "PATH": "/usr/bin:/bin", "HOME": NSHomeDirectory(), "GIT_TERMINAL_PROMPT": "0",
      "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_ALLOW_PROTOCOL": "",
      "GIT_NO_LAZY_FETCH": "1", "GIT_PAGER": "cat",
    ]
    p.standardOutput = pipe
    p.standardError = FileHandle.nullDevice
    try p.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    guard p.terminationStatus == 0 else { throw DiskError("Git worktree data unavailable") }
    return data
  }
  public static func stagedCount(_ path: String) throws -> Int {
    let data = try output(
      path,
      [
        "diff", "--cached", "--ignore-submodules=all", "--no-renames", "--no-textconv",
        "--no-ext-diff", "--name-only", "-z", "--",
      ])
    return data.reduce(0) { $0 + ($1 == 0 ? 1 : 0) }
  }
  public static func remoteTips(_ path: String, head: String) throws -> [String] {
    guard (40...64).contains(head.count), head.allSatisfy({ $0.isHexDigit }) else { return [] }
    let data = try output(
      path, ["for-each-ref", "--points-at", head, "--format=%(refname:short)", "refs/remotes/"])
    return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
  }
  public static func list(_ path: String) throws -> [Worktree] {
    let data = try output(path, ["worktree", "list", "--porcelain", "-z"])
    let records = String(decoding: data, as: UTF8.self).components(separatedBy: "\0\0")
    var result = [Worktree]()
    for row in records {
      let fields = row.components(separatedBy: "\0")
      guard let first = fields.first, first.hasPrefix("worktree ") else { continue }
      let location = String(first.dropFirst(9))
      func field(_ key: String) -> String {
        fields.first { $0.hasPrefix(key) }.map { String($0.dropFirst(key.count)) } ?? "—"
      }
      result.append(
        .init(
          path: location, head: field("HEAD "), branch: field("branch refs/heads/"),
          main: result.first?.path ?? location, detached: fields.contains("detached"),
          locked: fields.contains { $0.hasPrefix("locked") }))
    }
    return result
  }
}
