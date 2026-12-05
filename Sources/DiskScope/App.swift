import DiskCore
import SwiftUI

@main struct DiskScopeApp: App {
  @StateObject private var model = Model()
  @AppStorage("appearance") var appearance = "auto"
  var body: some Scene {
    Window("DiskScope", id: "main") {
      Shell().environmentObject(model)
        .preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil)
        .tint(lavender)
        .frame(minWidth: 940, minHeight: 610)
        .onAppear {
          NSApp.setActivationPolicy(.regular)
          NSApp.activate(ignoringOtherApps: true)
          if let i = CommandLine.arguments.firstIndex(of: "--scan"),
            i + 1 < CommandLine.arguments.count
          {
            model.page = .explorer
            model.scan(URL(fileURLWithPath: CommandLine.arguments[i + 1]))
          }
        }
    }.defaultSize(width: 1190, height: 780)
      .commands {
        CommandMenu(word("Storage", "Almacenamiento")) {
          Button(word("Scan folder…", "Escanear carpeta…")) { model.pick() }.keyboardShortcut("o")
            .disabled(model.busy)
          Button(word("Search inventory", "Buscar en el inventario")) { model.globalSearch = true }
            .keyboardShortcut("f")
          Button(Page.explorer.title) { model.page = .explorer }.keyboardShortcut("2")
          Button(Page.overview.title) { model.page = .overview }.keyboardShortcut("1")
          Button(Page.settings.title) { model.page = .settings }.keyboardShortcut(",")
        }
      }
  }
}

struct Shell: View {
  @EnvironmentObject var m: Model
  @AppStorage("language") var language = "auto"
  @AppStorage("units") var units = "GB"
  @Environment(\.colorScheme) var scheme
  @State var search = ""
  var sections: [(String, [Page])] {
    [
      (word("Storage", "Almacenamiento"), [.overview, .explorer, .largest, .duplicates]),
      (word("Developer tools", "Desarrollo"), [.projects, .worktrees, .models, .caches]),
      (word("Management", "Gestión"), [.cleanup, .archive, .reports, .history]),
      (word("System", "Sistema"), [.settings, .about]),
    ]
  }
  var body: some View {
    NavigationSplitView {
      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 9) {
          Image(nsImage: NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)).resizable()
            .frame(width: 29, height: 29)
          Text("DiskScope").font(.title2.bold())
        }.padding(.horizontal, 16).padding(.vertical, 10)
        List(selection: $m.page) {
          ForEach(sections, id: \.0) { section in
            Section(section.0) {
              ForEach(section.1) { p in Label(p.title, systemImage: p.icon).tag(p) }
            }
          }
        }.listStyle(.sidebar)
        Divider()
        Label(word("Read-only", "Solo lectura"), systemImage: "lock.shield").font(.caption)
          .foregroundStyle(.secondary).padding(14)
      }.navigationSplitViewColumnWidth(min: 175, ideal: 192, max: 245)
    } detail: {
      VStack(spacing: 0) {
        if m.busy {
          HStack {
            ProgressView().controlSize(.small)
            TimelineView(.periodic(from: m.scanStarted, by: 1)) { tick in
              Text(
                "\(m.progress?.files ?? 0) " + word("files", "archivos") + " · "
                  + String(format: "%.1f s", max(0, tick.date.timeIntervalSince(m.scanStarted)))
              )
              .monospacedDigit()
            }
            Spacer()
            Button(m.paused ? word("Resume", "Continuar") : word("Pause", "Pausar")) {
              m.togglePause()
            }
            Button(word("Cancel", "Cancelar")) { m.stop() }
          }.padding(10)
          Divider()
        }
        content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }.background(
        scheme == .dark
          ? Color(red: 0.052, green: 0.053, blue: 0.075) : Color(nsColor: .windowBackgroundColor)
      )
      .navigationTitle(m.page?.title ?? "DiskScope")
      .toolbar {
        Button {
          m.globalSearch = true
        } label: {
          Image(systemName: "magnifyingglass")
        }.help(word("Search inventory", "Buscar en el inventario"))
        Menu {
          Button(word("Choose folder…", "Elegir carpeta…")) { m.pick() }
          Button(word("Home folder", "Carpeta personal")) {
            m.scan(FileManager.default.homeDirectoryForCurrentUser)
          }
          ForEach(
            FileManager.default.mountedVolumeURLs(
              includingResourceValuesForKeys: nil, options: .skipHiddenVolumes) ?? [], id: \.self
          ) { url in
            Button(url.lastPathComponent.isEmpty ? "/" : url.lastPathComponent) { m.scan(url) }
          }
        } label: {
          Label(word("Scan", "Escanear"), systemImage: "viewfinder")
        }.disabled(m.busy)
      }
    }
    .id(language + "-" + units)
    .alert(
      word("DiskScope message", "Mensaje de DiskScope"),
      isPresented: Binding(get: { m.error != nil }, set: { if !$0 { m.error = nil } })
    ) {
      Button("OK") { m.error = nil }
    } message: {
      Text(m.error ?? "")
    }
    .sheet(isPresented: $m.globalSearch) {
      VStack(alignment: .leading, spacing: 14) {
        Text(word("Search inventory", "Buscar en el inventario")).font(.title2.bold())
        TextField(word("Name or path", "Nombre o ruta"), text: $search).onSubmit { submit() }
        HStack {
          Button(word("Close", "Cerrar")) { m.globalSearch = false }
          Spacer()
          Button(word("Search", "Buscar")) { submit() }.keyboardShortcut(.defaultAction)
        }
      }.padding(24).frame(width: 400)
    }
  }
  func submit() {
    m.filters = Filters()
    m.filters.text = search
    m.filters.mode = "all"
    m.globalSearch = false
    m.page = .largest
  }
  @ViewBuilder var content: some View {
    switch m.page ?? .overview {
    case .settings, .about, .archive, .history: Management()
    default:
      if let index = m.index {
        Group {
          switch m.page {
          case .overview: Overview(index: index)
          case .explorer: Explorer(index: index)
          case .largest: Largest(index: index)
          case .duplicates, .models, .caches, .projects, .worktrees: Intelligence(index: index)
          default: Management()
          }
        }.id(ObjectIdentifier(index))
      } else {
        ContentUnavailableView {
          Label(
            word("Choose a place to scan", "Elige qué quieres explorar"),
            systemImage: "chart.pie.fill")
        } description: {
          Text(
            word(
              "Map a folder or a volume on this Mac.",
              "Crea un mapa de una carpeta o un volumen de esta Mac."))
        } actions: {
          Button(word("Choose folder…", "Elegir carpeta…")) { m.pick() }.buttonStyle(
            .borderedProminent
          ).disabled(m.busy)
        }
      }
    }
  }
}
