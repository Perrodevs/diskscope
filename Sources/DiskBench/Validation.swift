import DiskCore
import Foundation

/// Record private, aggregate evidence from a single scan. The caller chooses the comparison scopes.
func validate(_ index: ScanIndex, out: URL, scopes: [String]) throws {
  let db = index.db
  func save(_ object: Any, _ name: String) throws {
    try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
      .write(to: out.appendingPathComponent(name), options: .withoutOverwriting)
  }
  let s = index.info
  try JSONEncoder().encode(s).write(
    to: out.appendingPathComponent("private-scan.json"), options: .withoutOverwriting)
  try save(db.query("SELECT * FROM issue"), "private-errors.json")
  try save(db.query("SELECT * FROM omission"), "private-omissions.json")
  try save(db.query("SELECT reason, count(*) FROM issue GROUP BY reason"), "error-counts.json")
  try save(
    db.query(
      "SELECT path,evidence,kind,allocated FROM item WHERE evidence!='' ORDER BY allocated DESC LIMIT 100"
    ), "private-candidates.json")
  let roots = scopes.isEmpty ? [s.root] : scopes
  var measurements = [[String: Any]]()
  for root in roots {
    let prefix = root + "/"
    let args: [Value] = [.text(root), .text(prefix), .text(prefix)]
    let scope = "(i.path=? OR substr(i.path,1,length(?))=?)"
    let cats = try db.query(
      "SELECT kind,count(*),sum(logical),sum(allocated) FROM item i WHERE dir=0 AND \(scope) GROUP BY kind",
      args)
    let projects = try db.query(
      "SELECT DISTINCT i.path FROM marker m JOIN item i ON i.id=m.parent WHERE \(scope)", args
    ).map { $0[0] }
    measurements.append(["root": root, "categories": cats, "projects": projects])
  }
  try save(measurements, "private-scopes.json")
  if let root = try index.entry(1) {
    let start = ProcessInfo.processInfo.systemUptime
    var mismatch = 0
    for _ in 0..<20 {
      let segments = try index.rings(root, depth: 4)
      for seg in segments
      where !seg.remainder
        && abs((seg.high - seg.low) - Double(seg.entry.logical) / Double(max(1, root.logical)))
          > 1e-8
      { mismatch += 1 }
    }
    try save(
      [
        "layout20s": ProcessInfo.processInfo.systemUptime - start, "proportionMismatches": mismatch,
        "directories": s.folders,
      ], "sunburst.json")
  }
  for format in ExportFormat.allCases {
    let report = try Report(.storage, index: index, anonymous: true)
    try report.data(format).write(
      to: out.appendingPathComponent("Almacenamiento." + format.rawValue),
      options: .withoutOverwriting)
  }
}
