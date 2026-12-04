import Foundation

public struct ArchiveRecord: Codable, Identifiable, Sendable {
  public var id = UUID(), date = Date()
  public var name = "", repository = "", visibility = "Private", commit = "", branch = "", tag = "",
    build = "", verification = "", previousBytes: Int64 = 0
  public init() {}
  public var url: URL? {
    let parts = repository.split(separator: "/", omittingEmptySubsequences: false)
    let allowed = CharacterSet(
      charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.")
    guard parts.count == 2,
      parts.allSatisfy({
        !$0.isEmpty && $0 != "." && $0 != ".." && $0.unicodeScalars.allSatisfy(allowed.contains)
      })
    else { return nil }
    return URL(string: "https://github.com/" + repository)
  }
  public var recovery: String { url.map { "git clone " + $0.absoluteString + ".git" } ?? "" }
}
public final class Ledger {
  private let db: Database
  public init(directory: URL? = nil) throws {
    let base =
      try directory
      ?? FileManager.default.url(
        for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
      ).appendingPathComponent("DiskScope")
    try FileManager.default.createDirectory(
      at: base, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let file = base.appendingPathComponent("summaries.sqlite")
    db = try Database(file.path)
    try db.exec(
      "CREATE TABLE IF NOT EXISTS history(stamp REAL PRIMARY KEY,value TEXT); CREATE TABLE IF NOT EXISTS archive(id TEXT PRIMARY KEY,value TEXT);"
    )
  }
  private func encode<T: Encodable>(_ object: T) throws -> String {
    String(decoding: try JSONEncoder().encode(object), as: UTF8.self)
  }
  public func record(_ info: ScanInfo, days: Int) throws {
    try db.run(
      "INSERT OR REPLACE INTO history VALUES(?,?)",
      [.real(info.date.timeIntervalSince1970), .text(try encode(info))])
    try prune(days: days)
  }
  public func prune(days: Int) throws {
    try db.run(
      "DELETE FROM history WHERE stamp < ?",
      [.real(Date().addingTimeInterval(-Double(days) * 86400).timeIntervalSince1970)])
  }
  public func clear() throws { try db.exec("DELETE FROM history; VACUUM;") }
  public func history() throws -> [ScanInfo] {
    try db.query("SELECT value FROM history ORDER BY stamp DESC").map {
      try JSONDecoder().decode(ScanInfo.self, from: Data($0[0].utf8))
    }
  }
  public func save(_ record: ArchiveRecord) throws {
    guard record.url != nil, !record.name.isEmpty else {
      throw DiskError("GitHub: owner/repository")
    }
    try db.run(
      "INSERT OR REPLACE INTO archive VALUES(?,?)",
      [.text(record.id.uuidString), .text(try encode(record))])
  }
  public func archives() throws -> [ArchiveRecord] {
    try db.query("SELECT value FROM archive ORDER BY rowid DESC").map {
      try JSONDecoder().decode(ArchiveRecord.self, from: Data($0[0].utf8))
    }
  }
}
