import DiskCore
import SwiftUI

struct Overview: View {
  @EnvironmentObject var m: Model
  let index: ScanIndex
  @State var folders = [Entry]()
  var s: ScanInfo { index.info }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        HStack {
          VStack(alignment: .leading, spacing: 4) {
            Text(s.volume).font(.largeTitle.bold())
            Text(m.displayPath(s.root)).font(.callout).foregroundStyle(.secondary).lineLimit(1)
              .truncationMode(.middle)
          }
          Spacer()
          Button {
            m.page = .explorer
          } label: {
            Label(Page.explorer.title, systemImage: "chart.donut")
          }.buttonStyle(.borderedProminent)
        }
        Panel {
          VStack(alignment: .leading, spacing: 16) {
            Label(
              word("Volume capacity · macOS", "Capacidad del volumen · macOS"),
              systemImage: "internaldrive"
            ).font(.headline)
            HStack {
              Metric(label: word("Capacity", "Capacidad"), value: s.capacity.map(bytes) ?? "—")
              Metric(
                label: word("Used", "Utilizado"),
                value: s.capacity.flatMap { c in s.available.map { bytes(c - $0) } } ?? "—")
              Metric(label: word("Available", "Disponible"), value: s.available.map(bytes) ?? "—")
            }
            if let c = s.capacity, let a = s.available, c > 0 {
              ProgressView(value: Double(c - a), total: Double(c)).tint(lavender)
            }
          }
        }
        Panel {
          VStack(alignment: .leading, spacing: 14) {
            Label(
              word("Scan distribution", "Distribución del escaneo"), systemImage: "chart.bar.fill"
            ).font(.headline)
            HStack {
              Metric(label: word("Logical", "Lógico"), value: bytes(s.logical))
              Metric(label: word("Allocated", "Asignado"), value: bytes(s.allocated))
              Metric(
                label: word("Potential recovery¹", "Recuperación estimada¹"),
                value: bytes(m.estimated))
            }
            GeometryReader { g in
              HStack(spacing: 0) {
                ForEach(Array(categories.enumerated()), id: \.element.key) { n, c in
                  Rectangle().fill((Kind(rawValue: c.key)?.color ?? .gray)).frame(
                    width: g.size.width * Double(c.value) / Double(max(1, s.logical)))
                }
              }
            }.frame(height: 12).clipShape(Capsule())
            ViewThatFits {
              HStack(spacing: 12) { legend }
              LazyVGrid(columns: [GridItem(.adaptive(minimum: 100))], alignment: .leading) {
                legend
              }
            }
            Text(
              word(
                "¹ Attributed bytes of rebuildable Python bytecode. Reclaimable space depends on shared blocks and snapshots.",
                "¹ Bytes atribuidos a bytecode de Python regenerable. El espacio recuperable depende de bloques compartidos y snapshots."
              )
            ).font(.caption).foregroundStyle(.secondary)
          }
        }
        HStack {
          Metric(label: word("Files", "Archivos"), value: s.files.formatted())
          Metric(label: word("Folders", "Carpetas"), value: s.folders.formatted())
          Metric(label: Page.projects.title, value: m.projectCount.formatted())
          Metric(label: word("Duration", "Duración"), value: String(format: "%.2f s", s.duration))
        }
        HStack(alignment: .top) {
          Panel {
            VStack(alignment: .leading) {
              Text(word("Largest folders", "Carpetas más grandes")).font(.headline)
              Rows(entries: folders, chosen: nil, action: m.enter, drill: m.enter)
            }
          }
          Panel {
            VStack(alignment: .leading) {
              Text(Page.projects.title).font(.headline)
              if m.projects.isEmpty {
                Text(word("No manifests in scope", "Sin manifiestos en el alcance"))
                  .foregroundStyle(.secondary)
              }
              Rows(
                entries: Array(m.projects.prefix(4)), chosen: nil, action: m.enter, drill: m.enter)
            }
          }
        }
        Panel {
          VStack(alignment: .leading, spacing: 8) {
            Text(word("Coverage", "Cobertura")).font(.headline)
            Text(
              "\(s.date.formatted()) · \(s.errors) " + word("errors", "errores")
                + " · \(s.skipped) " + word("omitted", "omitidos") + " · \(s.links) "
                + word("hard-link aliases", "alias de enlaces duros"))
            ForEach(m.issues.prefix(6), id: \.self) {
              Text($0.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
            }
            Button(Page.cleanup.title + " (\(m.candidates.count))") { m.page = .cleanup }
          }
        }
      }.padding(24)
    }.task(id: ObjectIdentifier(index)) {
      do {
        folders = try index.nodes("WHERE i.parent=1 AND i.dir=1 ORDER BY i.logical DESC LIMIT 4")
      } catch { m.error = error.localizedDescription }
    }
  }
  var categories: [(key: String, value: Int64)] { s.categories.sorted { $0.value > $1.value } }
  @ViewBuilder var legend: some View {
    ForEach(Array(categories.enumerated()), id: \.element.key) { n, c in
      HStack(spacing: 3) {
        Circle().fill((Kind(rawValue: c.key)?.color ?? .gray)).frame(width: 7, height: 7)
        Text(Kind(rawValue: c.key)?.title ?? c.key).font(.caption)
      }
    }
  }
}
struct Largest: View {
  @EnvironmentObject var m: Model
  let index: ScanIndex
  @State var rows = [Entry]()
  @State var selected: Entry?
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        TextField(word("Search path", "Buscar ruta"), text: $m.filters.text)
        TextField(word("Extension", "Extensión"), text: $m.filters.ext).frame(width: 95)
        Picker("Top", selection: $m.filters.limit) {
          ForEach([50, 100, 500], id: \.self) { Text(String($0)) }
        }.fixedSize()
      }
      HStack {
        Picker("", selection: $m.filters.mode) {
          Text(word("Files", "Archivos")).tag("files")
          Text(word("Folders", "Carpetas")).tag("folders")
          Text(word("All", "Todo")).tag("all")
        }
        Picker("", selection: $m.filters.kind) {
          Text(word("All categories", "Categorías")).tag("")
          ForEach(Kind.allCases, id: \.self) { Text($0.title).tag($0.rawValue) }
        }
        Picker("", selection: $m.filters.minimum) {
          Text(word("Any size", "Tamaño")).tag(Int64(0))
          ForEach([1, 100, 1000], id: \.self) { Text("≥ \($0) MB").tag(Int64($0) * 1_000_000) }
        }
        Picker("", selection: $m.filters.days) {
          Text(word("Any date", "Fecha")).tag(0)
          ForEach([30, 90, 365], id: \.self) { Text("≥ \($0) d").tag($0) }
        }
        Picker("", selection: $m.filters.sort) {
          Text(word("Size", "Tamaño")).tag("size")
          Text(word("Name", "Nombre")).tag("name")
          Text(word("Modified", "Modificado")).tag("date")
        }
      }.labelsHidden()
      Divider()
      HSplitView {
        ScrollView {
          if rows.isEmpty {
            Text(word("No matches", "Sin coincidencias")).foregroundStyle(.secondary).padding()
          }
          Rows(entries: rows, chosen: selected, action: { selected = $0 }, drill: m.enter)
        }
        if let selected {
          ScrollView { Inspector(entry: selected, parentSize: index.info.logical) }.frame(
            width: 210)
        }
      }
    }.padding(16).task(id: QueryKey(index: ObjectIdentifier(index), filters: m.filters)) {
      let f = m.filters
      do {
        try await Task.sleep(for: .milliseconds(120))
        let values = try await Task.detached { try index.largest(f) }.value
        try Task.checkCancellation()
        rows = values
        selected = values.first
      } catch { if !(error is CancellationError) { m.error = error.localizedDescription } }
    }
  }
  struct QueryKey: Equatable { let index: ObjectIdentifier, filters: Filters }
}
