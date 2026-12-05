import DiskCore
import SwiftUI

final class PauseGate: @unchecked Sendable {
  private let condition = NSCondition()
  private var paused = false
  func set(_ value: Bool) {
    condition.lock()
    paused = value
    condition.broadcast()
    condition.unlock()
  }
  func check() throws {
    condition.lock()
    while paused && !Task.isCancelled {
      _ = condition.wait(until: Date(timeIntervalSinceNow: 0.15))
    }
    condition.unlock()
    try Task.checkCancellation()
  }
}
@MainActor final class Model: ObservableObject {
  @Published var page: Page? = .overview
  @Published var index: ScanIndex?
  @Published var progress: ProgressInfo?
  private(set) var scanStarted = Date()
  @Published var busy = false
  @Published var paused = false
  @Published var error: String?
  @Published var trail = [Entry]()
  @Published var selected: Entry?
  @Published var filters = Filters()
  @Published var basket = Set<Entry>()
  @Published var projects = [Entry]()
  @Published var candidates = [Entry]()
  @Published var models = [Entry]()
  @Published var caches = [Entry]()
  @Published var gitRoots = [Entry]()
  @Published var projectCount = 0
  @Published var estimated: Int64 = 0
  @Published var issues = [[String]]()
  @Published var history = [ScanInfo]()
  @Published var archives = [ArchiveRecord]()
  @Published var globalSearch = false
  func displayPath(_ path: String) -> String {
    guard UserDefaults.standard.bool(forKey: "relativePaths"), let root = index?.info.root else {
      return path
    }
    if path == root { return "./" }
    return path.hasPrefix(root + "/") ? "./" + path.dropFirst(root.count + 1) : path
  }
  private var job: Task<Void, Never>?, gate = PauseGate()
  private(set) var ledger: Ledger?
  init() {
    do {
      ledger = try Ledger()
      try ledger?.prune(days: UserDefaults.standard.object(forKey: "retention") as? Int ?? 30)
      try reloadLedger()
    } catch { self.error = error.localizedDescription }
  }
  func reloadLedger() throws {
    history = try ledger?.history() ?? []
    archives = try ledger?.archives() ?? []
  }
  func pick() {
    let p = NSOpenPanel()
    p.canChooseDirectories = true
    p.canChooseFiles = false
    if p.runModal() == .OK, let url = p.url { scan(url) }
  }
  func scan(_ url: URL) {
    guard !busy else { return }
    scanStarted = Date()
    busy = true
    paused = false
    progress = nil
    error = nil
    let defaults = UserDefaults.standard
    var options = Options()
    options.hidden = defaults.object(forKey: "hidden") as? Bool ?? true
    options.depth = defaults.object(forKey: "depth") as? Int ?? 512
    options.excluded = Set(
      (defaults.string(forKey: "exclude") ?? "").split(separator: "\n").map(String.init))
    let gate = PauseGate()
    self.gate = gate
    job = Task.detached(priority: .utility) { [self] in
      do {
        let result = try Scanner.scan(url, options: options, checkpoint: gate.check) { p in
          Task { @MainActor in self.progress = p }
        }
        let roots = try result.projects()
        let review = try result.candidates()
        let models = try result.models()
        let caches = try result.caches()
        let git = try result.gitRoots()
        let root = try result.entry(1)
        let count = try result.db.query("SELECT count(distinct parent) FROM marker").first?.first
        let sum = try result.db.query(
          "SELECT sum(allocated) FROM item WHERE evidence='cpython-source'"
        ).first?.first
        let issues = try result.db.query("SELECT * FROM issue LIMIT 100")
        try Task.checkCancellation()
        await MainActor.run {
          self.job = nil
          self.index = result
          self.projects = roots
          self.candidates = review
          self.models = models
          self.caches = caches
          self.gitRoots = git
          self.projectCount = Int(count ?? "") ?? 0
          self.estimated = Int64(sum ?? "") ?? 0
          self.issues = issues
          self.trail = root.map { [$0] } ?? []
          self.selected = root
          self.basket = []
          self.busy = false
          self.progress = nil
          self.paused = false
          do {
            if defaults.object(forKey: "keepHistory") as? Bool ?? true {
              try self.ledger?.record(
                result.info, days: defaults.object(forKey: "retention") as? Int ?? 30)
              try self.reloadLedger()
            }
          } catch { self.error = error.localizedDescription }
        }
      } catch {
        let cancelled = error is CancellationError
        await MainActor.run {
          self.job = nil
          self.busy = false
          self.paused = false
          self.progress = nil
          if !cancelled { self.error = error.localizedDescription }
        }
      }
    }
  }
  func stop() {
    job?.cancel()
    gate.set(false)
  }
  func togglePause() {
    paused.toggle()
    gate.set(paused)
  }
  func enter(_ e: Entry) {
    guard let index, e.dir else {
      selected = e
      return
    }
    do {
      var path = [e]
      var p = e
      while p.parent > 0, let parent = try index.entry(p.parent) {
        path.append(parent)
        p = parent
      }
      withAnimation(.easeOut(duration: 0.17)) {
        trail = path.reversed()
        selected = e
        page = .explorer
      }
    } catch { self.error = error.localizedDescription }
  }
}
