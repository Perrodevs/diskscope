import DiskCore
import SwiftUI

struct Intelligence: View {
  let index: ScanIndex
  @EnvironmentObject var m: Model
  @State var selected: Entry?
  @State var breakdown = [[String]]()
  @State var trees = [Worktree]()
  @State var duplicate: DuplicateResult?
  @State var job: Task<Void, Never>?
  @State var detailError = ""
  @State var staged: Int?
  @State var refs = [String: [String]]()
  var entries: [Entry] {
    switch m.page {
    case .models: return m.models
    case .caches: return m.caches
    case .worktrees: return m.gitRoots
    default: return m.projects
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if m.page == .duplicates {
        HStack {
          Text(
            word(
              "Verify matching files with SHA-256.", "Verifica archivos coincidentes con SHA-256.")
          ).foregroundStyle(.secondary)
          Spacer()
          if job != nil {
            ProgressView().controlSize(.small)
            Button(word("Cancel", "Cancelar")) { job?.cancel() }
          } else {
            Button(word("Find duplicates", "Buscar duplicados")) { find() }.buttonStyle(
              .borderedProminent)
          }
        }
        if let duplicate {
          Text(
            "\(duplicate.groups.count) " + word("groups", "grupos") + " · \(duplicate.failures) "
              + word("unreadable or changed", "inaccesibles o modificados"))
          ScrollView {
            LazyVStack(alignment: .leading) {
              ForEach(duplicate.groups) { group in
                Panel {
                  VStack(alignment: .leading) {
                    Text(
                      bytes(group.redundant) + " · "
                        + word("logical redundancy", "redundancia lógica")
                    ).font(.headline)
                    Text("SHA-256 " + group.id).font(.caption.monospaced()).textSelection(.enabled)
                    if group.members.count > 200 {
                      Text(word("Showing the first 200 locations", "Primeras 200 ubicaciones"))
                    }
                    ForEach(group.members.prefix(200)) { e in
                      HStack {
                        VStack(alignment: .leading) {
                          Text(e.path).textSelection(.enabled)
                          Text(bytes(e.logical) + " · " + e.date.formatted()).foregroundStyle(
                            .secondary)
                        }
                        Spacer()
                        Button {
                          if m.basket.contains(e) { m.basket.remove(e) } else { m.basket.insert(e) }
                        } label: {
                          Image(systemName: m.basket.contains(e) ? "checkmark" : "plus")
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        } else {
          Spacer()
        }
      } else {
        Text(subtitle).foregroundStyle(.secondary)
        if entries.isEmpty {
          ContentUnavailableView(
            word("No matches in this scan", "Sin coincidencias en este escaneo"),
            systemImage: m.page?.icon ?? "folder")
        } else {
          HSplitView {
            ScrollView {
              Rows(entries: entries, chosen: selected, action: { selected = $0 }, drill: m.enter)
            }.frame(minWidth: 220)
            ScrollView {
              if let e = selected {
                VStack(alignment: .leading) {
                  if m.page == .projects {
                    Text(e.detail).font(.headline)
                    ForEach(breakdown, id: \.self) { r in
                      LabeledContent(
                        Kind(rawValue: r[0])?.title ?? r[0], value: bytes(Int64(r[1]) ?? 0))
                    }
                  }
                  if m.page == .worktrees {
                    if let staged {
                      Text(word("Staged changes", "Cambios en el índice") + " · " + String(staged))
                    }
                    ForEach(trees) { t in
                      VStack(alignment: .leading, spacing: 4) {
                        Text(t.detached ? "Detached HEAD" : t.branch).font(.headline)
                        Text(t.path)
                        Text(String(t.head.prefix(12))).font(.caption.monospaced())
                        Text(word("Main repository", "Repositorio principal") + " · " + t.main)
                          .font(.caption)
                        if let tips = refs[t.head], !tips.isEmpty {
                          Text(
                            word("Local remote refs", "Referencias remotas locales") + " · "
                              + tips.joined(separator: ", ")
                          ).font(.caption)
                        }
                        Text(
                          t.locked
                            ? word("Locked", "Bloqueado")
                            : word("Backup unverified", "Respaldo sin verificar")
                        ).foregroundStyle(.orange)
                      }.padding(.bottom, 8)
                    }
                  }
                  if m.page == .models { Text(modelLabel(e)).font(.headline) }
                  if !detailError.isEmpty { Text(detailError).foregroundStyle(.secondary) }
                  Inspector(entry: e, parentSize: index.info.logical)
                }.padding(12)
              }
            }.frame(minWidth: 245)
          }
        }
      }
    }.padding(18)
      .onAppear { selected = entries.first }.onChange(of: m.page) { _, _ in selected = entries.first
      }
      .task(id: "\(ObjectIdentifier(index))-\(selected?.id ?? 0)-\(String(describing:m.page))") {
        trees = []
        refs = [:]
        staged = nil
        breakdown = []
        detailError = ""
        guard let selected else { return }
        let page = m.page
        do {
          if page == .worktrees {
            let (rows, tips, changes) = try await Task.detached {
              let rows = try GitInventory.list(selected.path)
              var tips = [String: [String]]()
              for t in rows where tips[t.head] == nil {
                tips[t.head] = try? GitInventory.remoteTips(selected.path, head: t.head)
              }
              return (rows, tips, try? GitInventory.stagedCount(selected.path))
            }.value
            try Task.checkCancellation()
            trees = rows
            refs = tips
            staged = changes
          }
          if page == .projects {
            let rows = try await Task.detached { try index.projectBreakdown(selected) }.value
            try Task.checkCancellation()
            breakdown = rows
          }
        } catch { if !(error is CancellationError) { detailError = error.localizedDescription } }
      }.onDisappear { job?.cancel() }
  }
  var subtitle: String {
    switch m.page {
    case .projects:
      return word(
        "Folder totals include nested projects. The breakdown counts only files owned by the selected project.",
        "El total incluye proyectos anidados. El desglose cuenta solo archivos del proyecto seleccionado."
      )
    case .models:
      return word(
        "Detected from format and path. Manage installations in the owning application.",
        "Detección por formato y ruta. Administra las instalaciones desde su aplicación.")
    case .worktrees:
      return word(
        "Select a repository to inspect its local Git registrations. Remote backups and active processes are unverified.",
        "Selecciona un repositorio para ver sus registros Git. Respaldos remotos y procesos activos sin verificar."
      )
    default:
      return word(
        "Known tool cache locations. Review dependencies and active tools before any manual cleanup.",
        "Ubicaciones conocidas de caché. Revisa dependencias y herramientas activas antes de una limpieza manual."
      )
    }
  }
  func modelLabel(_ e: Entry) -> String {
    let p = e.path.lowercased()
    let manager =
      p.contains(".ollama/")
      ? "Ollama"
      : p.contains("lmstudio") || p.contains("lm studio")
        ? "LM Studio"
        : p.contains("huggingface") ? "Hugging Face" : word("Local model", "Modelo local")
    let q = e.name.range(
      of: #"(?i)(?:Q[2-8](?:_K)?(?:_[SML0-9])?|[248]bit|F16|BF16)"#, options: .regularExpression)
    return [
      manager, (e.name as NSString).pathExtension.uppercased(), q.map { String(e.name[$0]) } ?? "",
    ].filter { !$0.isEmpty }.joined(separator: " · ")
  }
  func find() {
    duplicate = nil
    let worker = Task.detached(priority: .utility) { try index.duplicates() }
    job = Task {
      defer { job = nil }
      do {
        duplicate = try await withTaskCancellationHandler(
          operation: { try await worker.value }, onCancel: { worker.cancel() })
      } catch { if !(error is CancellationError) { m.error = error.localizedDescription } }
    }
  }
}
