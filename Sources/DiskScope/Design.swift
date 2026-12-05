import DiskCore
import SwiftUI

func word(_ en: String, _ es: String) -> String {
  let lang = UserDefaults.standard.string(forKey: "language") ?? "auto"
  return
    (lang == "es" || (lang == "auto" && Locale.preferredLanguages.first?.hasPrefix("es") == true))
    ? es : en
}
let lavender = Color(red: 0.67, green: 0.58, blue: 0.99)
let palette: [Color] = [
  lavender, .init(red: 0.28, green: 0.78, blue: 0.94), .init(red: 0.42, green: 0.84, blue: 0.68),
  .init(red: 0.99, green: 0.72, blue: 0.42), .init(red: 0.95, green: 0.49, blue: 0.63),
  .init(red: 0.48, green: 0.58, blue: 0.97),
]
func bytes(_ value: Int64) -> String {
  let binary = UserDefaults.standard.string(forKey: "units") == "GiB"
  let step = binary ? 1024.0 : 1000.0
  let units = binary ? ["B", "KiB", "MiB", "GiB", "TiB"] : ["B", "KB", "MB", "GB", "TB"]
  var n = Double(value)
  var i = 0
  while abs(n) >= step && i < units.count - 1 {
    n /= step
    i += 1
  }
  return n.formatted(.number.precision(.fractionLength(0...(i == 0 ? 0 : 2)))) + " " + units[i]
}
extension Kind {
  var color: Color {
    switch self {
    case .source: return lavender
    case .documents: return .blue
    case .media: return .pink
    case .builds: return .orange
    case .dependencies: return .cyan
    case .models: return .mint
    case .caches: return .yellow
    case .protected: return .indigo
    case .other: return .gray
    }
  }
  var title: String {
    switch self {
    case .other: return word("Other", "Otros")
    case .source: return word("Source", "Código")
    case .media: return word("Media", "Multimedia")
    case .documents: return word("Documents", "Documentos")
    case .protected: return word("Protected", "Protegidos")
    case .builds: return word("Builds", "Compilaciones")
    case .dependencies: return word("Dependencies", "Dependencias")
    case .models: return word("Models", "Modelos")
    case .caches: return word("Caches", "Cachés")
    }
  }
}
enum Page: String, CaseIterable, Identifiable {
  case overview, explorer, largest, duplicates, projects, worktrees, models, caches, cleanup,
    archive, reports, history, settings, about
  var id: Self { self }
  var title: String {
    switch self {
    case .overview: return word("Overview", "Resumen")
    case .explorer: return word("Disk Explorer", "Explorador")
    case .largest: return word("Largest Files", "Archivos grandes")
    case .duplicates: return word("Duplicates", "Duplicados")
    case .projects: return word("Projects", "Proyectos")
    case .worktrees: return "Worktrees"
    case .models: return word("AI Models", "Modelos de IA")
    case .caches: return word("Developer Caches", "Cachés de desarrollo")
    case .cleanup: return word("Smart Cleanup", "Revisión de limpieza")
    case .archive: return word("Project Archive", "Archivo de proyectos")
    case .reports: return word("Reports", "Informes")
    case .history: return word("History", "Historial")
    case .settings: return word("Settings", "Ajustes")
    case .about: return word("About DiskScope", "Acerca de DiskScope")
    }
  }
  var icon: String {
    [
      "chart.bar.xaxis", "circle.hexagongrid", "arrow.up.arrow.down", "square.on.square",
      "chevron.left.forwardslash.chevron.right", "point.3.connected.trianglepath.dotted", "cpu",
      "externaldrive", "checklist", "archivebox", "doc.richtext", "clock.arrow.circlepath",
      "slider.horizontal.3", "info.circle",
    ][Page.allCases.firstIndex(of: self)!]
  }
}
struct Panel<Content: View>: View {
  @ViewBuilder var content: Content
  var body: some View {
    content.padding(18).frame(maxWidth: .infinity, alignment: .leading)
      .background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 14))
      .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.10)))
  }
}
struct Metric: View {
  var label: String, value: String
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(label).font(.callout).foregroundStyle(.secondary)
      Text(value).font(.title2.weight(.semibold)).monospacedDigit()
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}
func reveal(_ e: Entry) {
  if e.dir && NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: e.path) { return }
  NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: e.path)])
}
