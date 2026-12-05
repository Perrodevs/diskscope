import XCTest

@testable import DiskCore

final class ScanTests: XCTestCase {
  var root: URL!
  override func setUpWithError() throws {
    root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(
      UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
  }
  override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }
  func put(_ relative: String, _ bytes: Int = 3) throws {
    let file = root.appendingPathComponent(relative)
    try FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(repeating: 65, count: bytes).write(to: file)
  }
  func testSparseLinksAndTreeTotals() throws {
    try put("a/data")
    let original = root.appendingPathComponent("a/data")
    XCTAssertEqual(link(original.path, root.appendingPathComponent("alias").path), 0)
    try FileManager.default.createSymbolicLink(
      at: root.appendingPathComponent("a/loop"), withDestinationURL: root)
    try put("sparse", 0)
    XCTAssertEqual(truncate(root.appendingPathComponent("sparse").path, 1 << 26), 0)
    let scan = try Scanner.scan(root)
    XCTAssertEqual(scan.info.files, 2)
    XCTAssertEqual(scan.info.links, 1)
    XCTAssertEqual(scan.info.logical, (1 << 26) + 3)
    XCTAssertLessThan(scan.info.allocated, scan.info.logical)
    XCTAssertEqual(
      try scan.db.query("SELECT logical,files,folders FROM item WHERE id=1").first,
      [String(scan.info.logical), "2", "1"])
  }
  func testProjectEvidenceAndExclusions() throws {
    for file in [
      "pkg/package.json", "pkg/node_modules/dep/package.json", "pkg/nested/Package.swift",
      "App.app/node_modules/a", "outside/build/a", ".hidden/a", "ignored/a",
    ] { try put(file) }
    var options = Options()
    options.excluded = ["ignored"]
    options.hidden = false
    let scan = try Scanner.scan(root, options: options)
    XCTAssertEqual(scan.info.files, 5)
    XCTAssertEqual(
      try scan.db.query("SELECT tech FROM marker ORDER BY tech"), [["Node.js"], ["Swift"]])
    XCTAssertEqual(
      try scan.db.query("SELECT name FROM item WHERE evidence!=''"), [["node_modules"]])
    XCTAssertEqual(
      try scan.db.query("SELECT kind FROM item WHERE path LIKE '%App.app/node_modules'"),
      [["protected"]])
  }
  func testCancelAndDenied() throws {
    for i in 0..<140 { try put("a/\(i)") }
    var n = 0
    XCTAssertThrowsError(
      try Scanner.scan(
        root,
        checkpoint: {
          n += 1
          if n == 2 { throw CancellationError() }
        }))
    let dir = root.appendingPathComponent("a")
    guard geteuid() != 0 else { throw XCTSkip("Requires non-root") }
    XCTAssertEqual(chmod(dir.path, 0), 0)
    defer { chmod(dir.path, 0o700) }
    let scan = try Scanner.scan(root)
    XCTAssertGreaterThan(scan.info.errors, 0)
    XCTAssertEqual(scan.info.files, 0)
  }
}

extension ScanTests {
  func testExactDuplicatesAndChangedContent() throws {
    try put("a", 90000)
    try put("b", 90000)
    try put("c", 90000)
    let c = root.appendingPathComponent("c")
    let f = try FileHandle(forWritingTo: c)
    try f.seek(toOffset: 40000)
    try f.write(contentsOf: Data([0]))
    try f.close()
    try put("gone", 90000)
    let scan = try Scanner.scan(root)
    try FileManager.default.removeItem(at: root.appendingPathComponent("gone"))
    let result = try scan.duplicates()
    let diag = try scan.db.query("SELECT name,kind,dev,ino FROM item")
    XCTAssertEqual(result.groups.count, 1, "failures=\(result.failures) rows=\(diag)")
    guard !result.groups.isEmpty else { return }
    XCTAssertEqual(Set(result.groups[0].members.map(\.name)), ["a", "b"])
    XCTAssertEqual(result.groups[0].redundant, 90000)
    XCTAssertEqual(result.failures, 1)
    let e = result.groups[0].members[0]
    XCTAssertTrue(try scan.unchanged(e))
    try Data([0]).write(to: URL(fileURLWithPath: e.path))
    XCTAssertFalse(try scan.unchanged(e))
  }
  func testOwnedBreakdownAndRings() throws {
    try put("Package.swift", 7)
    try put("nested/package.json", 5)
    for i in 0..<40 { try put("nested/\(i)", 5) }
    let scan = try Scanner.scan(root)
    let e = try XCTUnwrap(try scan.entry(1))
    XCTAssertEqual(try scan.projectBreakdown(e), [["source", "7"]])
    let segments = try scan.rings(e, depth: 4)
    XCTAssertEqual(
      segments.filter { $0.ring == 0 }.reduce(0) { $0 + $1.high - $1.low }, 1, accuracy: 0.00001)
    XCTAssertTrue(segments.contains(where: \.remainder))
  }
  func testGitWorktrees() throws {
    func git(_ args: [String]) throws {
      let p = Process()
      p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
      p.currentDirectoryURL = root
      p.arguments =
        [
          "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid", "-c",
          "commit.gpgSign=false", "-c", "core.hooksPath=/dev/null",
        ] + args
      p.standardError = FileHandle.nullDevice
      p.standardOutput = FileHandle.nullDevice
      try p.run()
      p.waitUntilExit()
      XCTAssertEqual(p.terminationStatus, 0)
    }
    try git(["init", "-b", "main"])
    try git(["commit", "--allow-empty", "-m", "fixture"])
    try git(["worktree", "add", "--detach", "linked tree"])
    try put("stage.txt")
    try git(["add", "--", "stage.txt"])
    try git(["update-ref", "refs/remotes/origin/main", "HEAD"])
    XCTAssertEqual(try GitInventory.stagedCount(root.path), 1)
    let list = try GitInventory.list(root.path)
    XCTAssertEqual(try GitInventory.remoteTips(root.path, head: list[0].head), ["origin/main"])
    XCTAssertEqual(list.count, 2)
    XCTAssertEqual(list[0].branch, "main")
    XCTAssertTrue(list[1].detached)
  }
}

extension ScanTests {
  func testFourFormatsAndAnonymization() throws {
    try put("private-name-article/unique-secret.data", 6)
    let index = try Scanner.scan(root)
    let r = try Report(.storage, index: index, anonymous: true)
    for f in ExportFormat.allCases {
      let data = try r.data(f)
      XCTAssertFalse(data.isEmpty)
      let text = String(decoding: data, as: UTF8.self)
      XCTAssertFalse(text.contains("unique-secret"))
      XCTAssertFalse(text.contains(root.path))
      if f == .pdf { XCTAssertTrue(text.hasPrefix("%PDF-")) }
    }
    XCTAssertTrue(
      String(
        decoding: try Report(.storage, index: index, anonymous: false).data(.html), as: UTF8.self
      ).contains("unique-secret"))
    XCTAssertThrowsError(try Report(.comparison, index: index, anonymous: true))
  }
  func testLedgerArchivesComparisonAndDryRunIsolation() throws {
    try put("source/a", 14)
    try put("source/b", 17)
    let scope = root.appendingPathComponent("source")
    let db = try Ledger(directory: root.appendingPathComponent("ledger"))
    let a = try Scanner.scan(scope)
    try db.record(a.info, days: 30)
    try put("source/c", 10)
    let b = try Scanner.scan(scope)
    let report = try Report(.comparison, index: b, anonymous: true, history: db.history())
    XCTAssertTrue(report.rows.contains { $0.label == "Logical bytes" && $0.value == "10" })
    let file = try XCTUnwrap(try b.children(1).first)
    try FileManager.default.removeItem(at: URL(fileURLWithPath: file.path))
    let other = try b.children(1).filter { $0.id != file.id }
    let review = try Report(.cleanup, index: b, anonymous: true, basket: [file])
    XCTAssertTrue(review.rows.contains { $0.value.contains("changed or missing") })
    XCTAssertTrue(other.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
    var rec = ArchiveRecord()
    rec.name = "Fixture"
    rec.repository = "owner/project"
    try db.save(rec)
    XCTAssertEqual(
      try db.archives().first?.recovery, "git clone https://github.com/owner/project.git")
    rec.repository = "owner/$(unsafe)"
    XCTAssertThrowsError(try db.save(rec))
    try db.clear()
    XCTAssertTrue(try db.history().isEmpty)
    XCTAssertEqual(try db.archives().count, 1)
  }
  func testSymlinkRootAndCloudExclusions() throws {
    try put("Library/CloudStorage/Vendor/placeholder")
    try put("local/source")
    let alias = root.appendingPathComponent("alias")
    try FileManager.default.createSymbolicLink(
      at: alias, withDestinationURL: root.appendingPathComponent("local"))
    XCTAssertThrowsError(try Scanner.scan(alias))
    XCTAssertEqual(try Scanner.scan(root).info.files, 1)
  }
}

extension ScanTests {
  func testBytecodeEvidenceAndProtectedBoundary() throws {
    try put("project/pyproject.toml")
    try put("project/module.py")
    let source = root.appendingPathComponent("project/module.py")
    var s = stat()
    XCTAssertEqual(lstat(source.path, &s), 0)
    try put("project/__pycache__/module.cpython-313.pyc", 0)
    let cache = root.appendingPathComponent("project/__pycache__/module.cpython-313.pyc")
    var header = Data([243, 13, 13, 10])
    for value in [UInt32(0), UInt32(truncatingIfNeeded: s.st_mtimespec.tv_sec), UInt32(s.st_size)] {
      var little = value.littleEndian
      withUnsafeBytes(of: &little) { header.append(contentsOf: $0) }
    }
    header.append(42)
    try header.write(to: cache)
    try put("project/__pycache__/unrelated.cpython-313.pyc", 20)
    try put("App.app/Contents/Resources/pyproject.toml")
    let index = try Scanner.scan(root)
    XCTAssertEqual(
      try index.db.query("SELECT name FROM item WHERE evidence='cpython-source'"),
      [["module.cpython-313.pyc"]])
    var options = Options()
    options.excluded = ["project"]
    XCTAssertThrowsError(try Scanner.scan(source.deletingLastPathComponent(), options: options))
    XCTAssertEqual(try Scanner.scan(root, options: options).info.files, 1)
  }
}

extension ScanTests {
  func testSearchFiltersAndDepth() throws {
    try put("one/source.swift", 60)
    try put("one/sub/a.swift", 40)
    try put("one/b.txt", 5)
    try put("one/<report>&.md", 2)
    let scan = try Scanner.scan(root)
    var f = Filters()
    f.minimum = 50
    f.ext = "swift"
    f.kind = "source"
    f.text = "one/"
    XCTAssertEqual(try scan.largest(f).map(\.name), ["source.swift"])
    f.days = 30
    XCTAssertTrue(try scan.largest(f).isEmpty)
    let html = String(
      decoding: try Report(.storage, index: scan, anonymous: false).data(.html), as: UTF8.self)
    XCTAssertTrue(html.contains("&lt;report&gt;&amp;.md"))
    XCTAssertFalse(html.contains("<report>"))
    var options = Options()
    options.depth = 1
    XCTAssertEqual(try Scanner.scan(root, options: options).info.files, 0)
  }
  func testDuplicateWithSharedPartialDigestAndAlternateLink() throws {
    let n = 200_000
    for file in ["a", "b", "c"] { try put(file, n) }
    XCTAssertEqual(
      link(root.appendingPathComponent("a").path, root.appendingPathComponent("alias").path), 0)
    let c = root.appendingPathComponent("c")
    let handle = try FileHandle(forWritingTo: c)
    try handle.seek(toOffset: 100_000)
    try handle.write(contentsOf: Data([0]))
    try handle.close()
    let scan = try Scanner.scan(root)
    let result = try scan.duplicates()
    XCTAssertEqual(scan.info.links, 1)
    XCTAssertEqual(result.groups.count, 1)
    let g = try XCTUnwrap(result.groups.first)
    XCTAssertEqual(g.members.count, 2)
    XCTAssertEqual(g.redundant, Int64(n))
  }
}

extension ScanTests {
  func testDataMountClassificationAndPhotoOmissions() throws {
    XCTAssertFalse(Policy.inheritsProtection("/System/Volumes/Data"))
    XCTAssertFalse(Policy.inheritsProtection("/System/Volumes/Data/Users/example/Projects"))
    XCTAssertTrue(Policy.inheritsProtection("/System/Volumes/Data/System/Library"))
    XCTAssertTrue(
      Policy.inheritsProtection("/System/Volumes/Data/Applications/Example.app/Contents"))
    try put("Pictures/Example.photoslibrary/originals/photo.jpg")
    try put("Library/Photos/database")
    try put("ordinary/a.swift")
    let index = try Scanner.scan(root)
    XCTAssertEqual(index.info.files, 1)
    XCTAssertEqual(index.info.omissions?["photo-library"], 2)
    XCTAssertEqual(
      try index.db.query("SELECT count(*) FROM omission WHERE reason='photo-library'"), [["2"]])
    XCTAssertThrowsError(try Scanner.scan(root.appendingPathComponent("Library/Photos")))
  }
}
