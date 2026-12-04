import Foundation

public struct Entry: Identifiable, Hashable, Sendable {
  public let id: Int64, parent: Int64, name: String, path: String, dir: Bool, kind: Kind
  public let logical: Int64, allocated: Int64, files: Int, folders: Int, date: Date,
    evidence: String
  public var detail: String
  init(_ a: [String]) {
    id = Int64(a[0])!
    parent = Int64(a[1])!
    name = a[2]
    path = a[3]
    dir = a[4] == "1"
    kind = Kind(rawValue: a[5]) ?? .other
    logical = Int64(a[6])!
    allocated = Int64(a[7])!
    files = Int(a[8])!
    folders = Int(a[9])!
    date = Date(timeIntervalSince1970: Double(a[10]) ?? 0)
    evidence = a[11]
    detail = a.count > 12 ? a[12] : ""
  }
}
public struct Segment: Identifiable, Sendable {
  public let entry: Entry, ring: Int, branch: Int, low: Double, high: Double, remainder: Bool
  public var id: String { "\(entry.id)-\(ring)-\(remainder)" }
}
public struct Filters: Equatable, Sendable {
  public var text = "", ext = "", kind = "", mode = "files"
  public var minimum: Int64 = 0, days = 0, limit = 100, sort = "size"
  public init() {}
}
extension ScanIndex {
  private var fields: String {
    "i.id,i.parent,i.name,i.path,i.dir,i.kind,i.logical,i.allocated,i.files,i.folders,i.modified,i.evidence"
  }
  public func nodes(_ suffix: String, _ args: [Value] = [], extra: String = "") throws -> [Entry] {
    try db.query("SELECT \(fields)\(extra) FROM item i \(suffix)", args).map(Entry.init)
  }
  public func entry(_ id: Int64) throws -> Entry? { try nodes("WHERE i.id=?", [.int(id)]).first }
  public func children(_ id: Int64, limit: Int = 100, offset: Int = 0) throws -> [Entry] {
    try nodes(
      "WHERE i.parent=? ORDER BY i.logical DESC,i.id LIMIT ? OFFSET ?",
      [.int(id), .int(Int64(limit)), .int(Int64(offset))])
  }
  public func rings(_ root: Entry, depth: Int) throws -> [Segment] {
    var segments = [Segment]()
    func draw(_ parent: Entry, _ ring: Int, _ start: Double, _ end: Double, _ inherited: Int?)
      throws
    {
      guard parent.dir, parent.logical > 0, ring < depth else { return }
      var at = start
      let children = try self.children(parent.id, limit: 32)
      for (i, child) in children.enumerated() {
        let width = Double(child.logical) / Double(parent.logical) * (end - start)
        guard width >= 0.002 else { break }
        let next = min(end, at + width)
        let branch = inherited ?? i
        segments.append(
          .init(entry: child, ring: ring, branch: branch, low: at, high: next, remainder: false))
        try draw(child, ring + 1, at, next, branch)
        at = next
      }
      if end - at > 0.000001 {
        segments.append(
          .init(
            entry: parent, ring: ring, branch: inherited ?? children.count, low: at, high: end,
            remainder: true))
      }
    }
    try draw(root, 0, 0, 1, nil)
    return segments
  }
  public func largest(_ f: Filters) throws -> [Entry] {
    var conditions = ["i.id!=1", "i.logical>=?"]
    var args: [Value] = [.int(f.minimum)]
    if f.mode != "all" {
      conditions.append("i.dir=?")
      args.append(.int(f.mode == "folders" ? 1 : 0))
    }
    if !f.text.isEmpty {
      conditions.append("instr(lower(i.path),lower(?))>0")
      args.append(.text(f.text))
    }
    if !f.ext.isEmpty {
      conditions.append("lower(substr(i.name,-length(?)))=lower(?)")
      let ext = "." + f.ext.trimmingCharacters(in: CharacterSet(charactersIn: "."))
      args += [.text(ext), .text(ext)]
    }
    if !f.kind.isEmpty {
      conditions.append("i.kind=?")
      args.append(.text(f.kind))
    }
    if f.days > 0 {
      conditions.append("i.modified<=?")
      args.append(.int(Int64(Date().timeIntervalSince1970) - Int64(f.days) * 86400))
    }
    let order =
      ["name": "i.name COLLATE NOCASE", "date": "i.modified DESC"][f.sort] ?? "i.logical DESC"
    args.append(.int(Int64(f.limit)))
    return try nodes(
      "WHERE " + conditions.joined(separator: " AND ") + " ORDER BY " + order + ",i.id LIMIT ?",
      args)
  }
  public func projects(limit: Int = 500) throws -> [Entry] {
    try nodes(
      "JOIN marker m ON m.parent=i.id GROUP BY i.id ORDER BY i.logical DESC LIMIT ?",
      [.int(Int64(limit))], extra: ",group_concat(m.tech, ' · ')")
  }
  public func candidates(limit: Int = 500) throws -> [Entry] {
    try nodes("WHERE i.evidence!='' ORDER BY i.allocated DESC LIMIT ?", [.int(Int64(limit))])
  }
  public func models() throws -> [Entry] {
    try nodes("WHERE i.kind='models' AND i.dir=0 ORDER BY i.logical DESC LIMIT 500")
  }
  public func caches() throws -> [Entry] {
    try nodes("WHERE i.evidence='cache-location' ORDER BY i.logical DESC LIMIT 500")
  }
  public func gitRoots() throws -> [Entry] {
    try nodes("JOIN marker m ON m.parent=i.id AND m.tech='Git' ORDER BY i.logical DESC LIMIT 500")
  }
}
