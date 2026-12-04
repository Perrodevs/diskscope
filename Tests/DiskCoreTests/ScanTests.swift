import XCTest
@testable import DiskCore

final class ScanTests: XCTestCase {
    var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at:root) }
    func put(_ relative: String, _ bytes: Int = 3) throws {
        let file = root.appendingPathComponent(relative)
        try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
        try Data(repeating:65,count:bytes).write(to:file)
    }
    func testSparseLinksAndTreeTotals() throws {
        try put("a/data")
        let original = root.appendingPathComponent("a/data")
        XCTAssertEqual(link(original.path,root.appendingPathComponent("alias").path),0)
        try FileManager.default.createSymbolicLink(at:root.appendingPathComponent("a/loop"),withDestinationURL:root)
        try put("sparse",0)
        XCTAssertEqual(truncate(root.appendingPathComponent("sparse").path,1<<26),0)
        let scan = try Scanner.scan(root)
        XCTAssertEqual(scan.info.files,2)
        XCTAssertEqual(scan.info.links,1)
        XCTAssertEqual(scan.info.logical,(1<<26)+3)
        XCTAssertLessThan(scan.info.allocated,scan.info.logical)
        XCTAssertEqual(try scan.db.query("SELECT logical,files,folders FROM item WHERE id=1").first,[String(scan.info.logical),"2","1"])
    }
    func testProjectEvidenceAndExclusions() throws {
        for file in ["pkg/package.json","pkg/node_modules/dep/package.json","pkg/nested/Package.swift","App.app/node_modules/a","outside/build/a",".hidden/a","ignored/a"] { try put(file) }
        var options = Options(); options.excluded = ["ignored"]; options.hidden = false
        let scan = try Scanner.scan(root,options:options)
        XCTAssertEqual(scan.info.files,5)
        XCTAssertEqual(try scan.db.query("SELECT tech FROM marker ORDER BY tech"),[["Node.js"],["Swift"]])
        XCTAssertEqual(try scan.db.query("SELECT name FROM item WHERE evidence!=''"),[["node_modules"]])
        XCTAssertEqual(try scan.db.query("SELECT kind FROM item WHERE path LIKE '%App.app/node_modules'"),[["protected"]])
    }
    func testCancelAndDenied() throws {
        for i in 0..<140 { try put("a/\(i)") }
        var n = 0
        XCTAssertThrowsError(try Scanner.scan(root, checkpoint:{ n += 1; if n == 2 { throw CancellationError() } }))
        let dir = root.appendingPathComponent("a")
        guard geteuid() != 0 else { throw XCTSkip("Requires non-root") }
        XCTAssertEqual(chmod(dir.path,0),0)
        defer { chmod(dir.path,0o700) }
        let scan = try Scanner.scan(root)
        XCTAssertGreaterThan(scan.info.errors,0)
        XCTAssertEqual(scan.info.files,0)
    }
}
