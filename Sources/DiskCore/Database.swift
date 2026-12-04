import Foundation
import NativeFS

public struct DiskError: LocalizedError {
  public let message: String
  public init(_ message: String) { self.message = message }
  public var errorDescription: String? { message }
}

public enum Value {
  case text(String)
  case int(Int64)
  case real(Double)
}

/// SQLite's default serialized connection supports independent prepared statements.
public final class Database: @unchecked Sendable {
  fileprivate var db: OpaquePointer?
  public init(_ path: String = "") throws {
    guard
      sqlite3_open_v2(
        path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil)
        == SQLITE_OK
    else {
      let message = String(cString: sqlite3_errmsg(db))
      sqlite3_close(db)
      throw DiskError(message)
    }
    sqlite3_busy_timeout(db, 4_000)
  }
  deinit { sqlite3_close(db) }
  func createScanIndexes(_ sql: String) throws {
    sqlite3_progress_handler(db, 2_000, { _ in Task.isCancelled ? 1 : 0 }, nil)
    defer { sqlite3_progress_handler(db, 0, nil, nil) }
    do { try exec(sql) } catch {
      try Task.checkCancellation()
      throw error
    }
  }
  public func exec(_ sql: String) throws {
    guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw error }
  }
  fileprivate var error: DiskError { DiskError(String(cString: sqlite3_errmsg(db))) }
  public func statement(_ sql: String) throws -> Statement { try Statement(self, sql) }
  public func query(_ sql: String, _ args: [Value] = []) throws -> [[String]] {
    let stmt = try statement(sql)
    try stmt.bind(args)
    var rows = [[String]]()
    while try stmt.next() {
      rows.append((0..<sqlite3_column_count(stmt.raw)).map { stmt.text($0) })
    }
    return rows
  }
  public func run(_ sql: String, _ args: [Value]) throws { try statement(sql).run(args) }
}

public final class Statement {
  let database: Database
  fileprivate var raw: OpaquePointer?
  fileprivate init(_ database: Database, _ sql: String) throws {
    self.database = database
    guard sqlite3_prepare_v2(database.db, sql, -1, &raw, nil) == SQLITE_OK else {
      throw database.error
    }
  }
  deinit { sqlite3_finalize(raw) }
  public func bind(_ args: [Value]) throws {
    sqlite3_reset(raw)
    for (n, value) in args.enumerated() {
      let i = Int32(n + 1)
      let result: Int32
      switch value {
      case .text(let v): result = ds_bind(raw, i, v)
      case .int(let v): result = sqlite3_bind_int64(raw, i, v)
      case .real(let v): result = sqlite3_bind_double(raw, i, v)
      }
      guard result == SQLITE_OK else { throw database.error }
    }
  }
  public func next() throws -> Bool {
    switch sqlite3_step(raw) {
    case SQLITE_ROW: return true
    case SQLITE_DONE: return false
    default: throw database.error
    }
  }
  public func text(_ i: Int32) -> String {
    sqlite3_column_text(raw, i).map { String(cString: $0) } ?? ""
  }
  public func run(_ args: [Value]) throws {
    try bind(args)
    _ = try next()
  }
}
