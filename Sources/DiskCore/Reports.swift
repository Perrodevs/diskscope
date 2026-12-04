import AppKit
import CoreText
import Foundation

public enum ReportType: String, CaseIterable {
  case storage = "Storage"
  case developer = "Developer Storage"
  case cleanup = "Cleanup"
  case comparison = "Comparison"
}
public enum ExportFormat: String, CaseIterable { case pdf, html, csv, json }
public struct ReportRow: Codable { public var section: String, label: String, value: String }
public struct Report: Codable {
  public var title: String, date: String, summary: String, rows: [ReportRow], method: String
  public var chart: [String: Int64]
  public init(
    _ type: ReportType, index: ScanIndex, anonymous: Bool, basket: [Entry] = [],
    history: [ScanInfo] = []
  ) throws {
    let s = index.info
    title = type.rawValue + " Report"
    date = ISO8601DateFormatter().string(from: s.date)
    rows = []
    chart = [:]
    method =
      "Physical traversal on one volume. Logical bytes and attributed 512-byte blocks are distinct. Hard-link aliases are counted once. Clones, snapshots and purgeable space can change actual free space."
    summary = "\(s.files) files and \(s.folders) directories in the scanned scope."
    func label(_ e: Entry) -> String { anonymous ? "Item \(e.id)" : e.path }
    func add(_ section: String, _ key: String, _ value: String) {
      rows.append(.init(section: section, label: key, value: value))
    }
    switch type {
    case .storage:
      add("Volume", "Scope", anonymous ? "Selected directory" : s.root)
      add("Volume", "Name", anonymous ? "Selected volume" : s.volume)
      add("Volume", "Capacity (bytes)", s.capacity.map(String.init) ?? "Unknown")
      add("Volume", "Available (bytes)", s.available.map(String.init) ?? "Unknown")
      add("Coverage", "Logical bytes", String(s.logical))
      add("Coverage", "Allocated bytes", String(s.allocated))
      add("Coverage", "Access errors", String(s.errors))
      add("Coverage", "Skipped entries", String(s.skipped))
      add("Coverage", "Hard-link aliases", String(s.links))
      add("Coverage", "Scan seconds", String(format: "%.3f", s.duration))
      chart = s.categories
      for (key, value) in chart.sorted(by: { $0.value > $1.value }) {
        add("Category", key, "\(value) B")
      }
      for dir in [0, 1] {
        for e in try index.nodes(
          "WHERE i.id!=1 AND i.dir=? ORDER BY i.logical DESC LIMIT 10", [.int(Int64(dir))])
        {
          add(dir == 1 ? "Largest folders" : "Largest files", label(e), "\(e.logical) B")
        }
      }
    case .developer:
      let projects = try index.projects()
      for e in projects { add("Project", label(e), "\(e.detail) · \(e.logical) B incl. nested") }
      for k in [Kind.dependencies, .builds, .caches, .models] {
        chart[k.rawValue] = s.categories[k.rawValue] ?? 0
        add("Category", k.rawValue, "\(chart[k.rawValue]!) B")
      }
      for e in try index.gitRoots() {
        add("Git inventory", label(e), "Local repository marker; backup unverified")
      }
      for e in try index.models() { add("AI model", label(e), "\(e.logical) B") }
      for e in try index.candidates() {
        add("Artifact", label(e), "\(e.evidence) · \(e.allocated) B attributed")
      }
    case .cleanup:
      summary = "Read-only review of \(basket.count) selected items. Operations executed: 0."
      add("Before", "Volume available", s.available.map { "\($0) B" } ?? "Unknown")
      for e in basket.sorted(by: { $0.id < $1.id }) {
        add(
          "Selection", label(e),
          "\(e.kind.rawValue) · \(e.allocated) B · "
            + ((try index.unchanged(e)) ? "metadata matches" : "changed or missing"))
      }
      add("Safety", "Protected category", "\(s.categories["protected"] ?? 0) logical B")
      add("After", "Measured recovery", "Unavailable; no cleanup performed")
      add("Recovery", "Restore instructions", "No files moved")
    case .comparison:
      guard
        let prior = history.first(where: {
          $0.root == s.root && $0.volume == s.volume && $0.configuration == s.configuration
            && $0.date < s.date
        })
      else { throw DiskError("A previous scan of the same scope and settings is required.") }
      summary =
        "Same-scope comparison with " + ISO8601DateFormatter().string(from: prior.date) + "."
      add("Change", "Logical bytes", String(s.logical - prior.logical))
      if let a = s.available, let b = prior.available {
        add("Change", "Volume available delta (all activity)", "\(a-b) B")
      }
      add("Change", "Verified cleanup recovery", "Unavailable")
      for key in Set(s.categories.keys).union(prior.categories.keys).sorted() {
        add("Category change", key, "\((s.categories[key] ?? 0)-(prior.categories[key] ?? 0)) B")
      }
      for (n, key) in (s.projectSizes ?? [:]).keys.sorted().enumerated() {
        if let new = s.projectSizes?[key], let old = prior.projectSizes?[key] {
          add("Project change", anonymous ? "Project \(n+1)" : key, "\(new-old) B")
        }
      }
    }
  }
  public func data(_ format: ExportFormat) throws -> Data {
    switch format {
    case .json:
      let encoder = JSONEncoder()
      encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
      return try encoder.encode(self)
    case .csv:
      func csv(_ value: String) -> String {
        let suspicious =
          value.trimmingCharacters(in: .whitespacesAndNewlines).first.map { "=+-@".contains($0) }
          ?? false
        let safe = (suspicious || value.hasPrefix("\t") || value.hasPrefix("\r") ? "'" : "") + value
        return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
      }
      let meta = [["DiskScope", title, date], ["Summary", summary, method]]
      return Data(
        ([["Section", "Item", "Value"]] + meta + rows.map { [$0.section, $0.label, $0.value] }).map
        { $0.map(csv).joined(separator: ",") }.joined(separator: "\r\n").utf8)
    case .html:
      func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
          .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(
            of: "\"", with: "&quot;")
      }
      let table = rows.map {
        "<tr><td>\(esc($0.section))</td><th>\(esc($0.label))</th><td>\(esc($0.value))</td></tr>"
      }.joined()
      let maximum = Double(max(1, chart.values.max() ?? 0))
      let bars = chart.sorted { $0.value > $1.value }.map {
        "<div>\(esc($0.key)) <meter min='0' max='1' value='\(Double($0.value)/maximum)'></meter> \($0.value) B</div>"
      }.joined()
      return Data(
        """
        <!doctype html><html lang="en"><meta charset="UTF-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>DiskScope · \(esc(title))</title><style>body{font:15px/1.55 system-ui;color:#21212b;max-width:960px;margin:3rem auto;padding:0 2rem}header{border-top:6px solid #8970ce}small{color:#565664}table{width:100%;border-collapse:collapse}th,td{text-align:left;overflow-wrap:anywhere;border-bottom:1px solid #ddd;padding:.45rem}meter{width:35%}footer{margin-top:2rem}</style><header><p>DiskScope / poshoDEV</p><h1>\(esc(title))</h1><small>\(esc(date))</small></header><p>\(esc(summary))</p>\(bars)<table><thead><tr><th>Section</th><th>Item</th><th>Value</th></tr></thead><tbody>\(table)</tbody></table><footer>\(esc(method))</footer></html>
        """.utf8)
    case .pdf: return try pdf()
    }
  }
  private func pdf() throws -> Data {
    let data = NSMutableData()
    var page = CGRect(x: 0, y: 0, width: 595, height: 842)
    guard let consumer = CGDataConsumer(data: data),
      let ctx = CGContext(consumer: consumer, mediaBox: &page, nil)
    else { throw DiskError("PDF renderer unavailable") }
    let ink = NSColor(calibratedWhite: 0.12, alpha: 1)
    let muted = NSColor(calibratedWhite: 0.34, alpha: 1)
    let accent = NSColor(calibratedRed: 0.40, green: 0.29, blue: 0.68, alpha: 1)
    var y: CGFloat = 0
    var number = 0
    func line(
      _ text: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ bold: Bool = false,
      _ color: NSColor = NSColor.black
    ) {
      let a = NSAttributedString(
        string: text,
        attributes: [
          .font: NSFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular),
          .foregroundColor: color,
        ])
      ctx.textPosition = CGPoint(x: x, y: y)
      CTLineDraw(CTLineCreateWithAttributedString(a), ctx)
    }
    func begin() {
      number += 1
      ctx.beginPDFPage(nil)
      ctx.setFillColor(accent.cgColor)
      ctx.fill(CGRect(x: 38, y: 794, width: 519, height: 3))
      line("DiskScope", 38, 767, 17, true, ink)
      line(date, 393, 770, 9, false, muted)
      line("poshoDEV  /  DiskScope", 38, 25, 9, false, muted)
      line("\(number)", 534, 25, 9, false, muted)
      y = 731
    }
    func room(_ height: CGFloat) {
      if y - height < 52 {
        ctx.endPDFPage()
        begin()
      }
    }
    func paragraph(
      _ text: String, _ x: CGFloat, _ width: CGFloat, _ size: CGFloat, _ color: NSColor
    ) {
      let ns = text as NSString
      let a = NSAttributedString(
        string: text, attributes: [.font: NSFont.systemFont(ofSize: size), .foregroundColor: color])
      let setter = CTTypesetterCreateWithAttributedString(a)
      var start = 0
      while start < ns.length {
        room(size + 5)
        let n = max(1, CTTypesetterSuggestLineBreak(setter, start, Double(width)))
        ctx.textPosition = CGPoint(x: x, y: y)
        CTLineDraw(CTTypesetterCreateLine(setter, CFRange(location: start, length: n)), ctx)
        y -= size + 5
        start += n
      }
    }
    begin()
    line(title, 38, y, 25, true, ink)
    y -= 26
    paragraph(summary, 38, 518, 11, ink)
    y -= 7
    if !chart.isEmpty {
      let maximum = Double(max(1, chart.values.max() ?? 0))
      for (key, value) in chart.sorted(by: { $0.value > $1.value }) {
        room(17)
        line(key, 38, y, 9, false, muted)
        ctx.setFillColor(accent.cgColor)
        ctx.fill(CGRect(x: 128, y: y - 1, width: 245 * Double(value) / maximum, height: 7))
        line("\(value) B", 385, y, 9, false, ink)
        y -= 15
      }
    }
    var section = ""
    for r in rows {
      room(r.section != section ? 63 : 30)
      if r.section != section {
        y -= 9
        line(r.section, 38, y, 13, true, accent)
        y -= 19
        section = r.section
      }
      paragraph(r.label + "   ·   " + r.value, 48, 500, 10, ink)
    }
    room(72)
    y -= 10
    line("Method & limitations", 38, y, 12, true, accent)
    y -= 18
    paragraph(method, 38, 518, 10, muted)
    ctx.endPDFPage()
    ctx.closePDF()
    return data as Data
  }
}
