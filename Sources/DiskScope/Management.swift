import Charts
import DiskCore
import SwiftUI
import UniformTypeIdentifiers

struct Management: View {
  @EnvironmentObject var m: Model
  @AppStorage("language") var language = "auto"
  @AppStorage("units") var units = "GB"
  @AppStorage("appearance") var appearance = "auto"
  @AppStorage("hidden") var hidden = true
  @AppStorage("exclude") var exclude = ""
  @AppStorage("depth") var depth = 512
  @AppStorage("relativePaths") var relativePaths = false
  @AppStorage("anonymous") var anonymous = true
  @AppStorage("keepHistory") var keepHistory = true
  @AppStorage("retention") var retention = 30
  @State var type = ReportType.storage
  @State var format = ExportFormat.pdf
  @State var archiveForm = false
  @State var clear = false
  @State var message = ""
  @State var working = false
  @State var record = ArchiveRecord()
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        switch m.page {
        case .settings: settings
        case .history: history
        case .archive: archive
        case .reports: reports
        case .cleanup: cleanup
        default: about
        }
        if !message.isEmpty { Text(message).foregroundStyle(.secondary).textSelection(.enabled) }
      }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
    }
    .onChange(of: m.page) { _, _ in message = "" }
    .alert(word("Erase scan history?", "¿Borrar el historial de escaneos?"), isPresented: $clear) {
      Button(word("Cancel", "Cancelar"), role: .cancel) {}
      Button(word("Erase history", "Borrar historial"), role: .destructive) {
        do {
          try m.ledger?.clear()
          try m.reloadLedger()
        } catch { m.error = error.localizedDescription }
      }
    }.sheet(isPresented: $archiveForm) { archiveFields }
  }
  var reports: some View {
    Panel {
      VStack(alignment: .leading, spacing: 18) {
        Text(word("Export scan results", "Exportar resultados")).font(.title2.bold())
        Picker(word("Report", "Informe"), selection: $type) {
          ForEach(ReportType.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        Picker(word("Format", "Formato"), selection: $format) {
          ForEach(ExportFormat.allCases, id: \.self) { Text($0.rawValue.uppercased()).tag($0) }
        }.pickerStyle(.segmented)
        Toggle(
          word("Anonymize paths, names and volume", "Anonimizar rutas, nombres y volumen"),
          isOn: $anonymous)
        Button(word("Save report…", "Guardar informe…")) { export() }.buttonStyle(
          .borderedProminent
        ).disabled(working)
      }
    }
  }
  func export() {
    guard let index = m.index else { return }
    let panel = NSSavePanel()
    panel.nameFieldStringValue = "DiskScope-" + type.rawValue + "." + format.rawValue
    if let content = UTType(filenameExtension: format.rawValue) {
      panel.allowedContentTypes = [content]
    }
    guard panel.runModal() == .OK, let dest = panel.url else { return }
    let t = type
    let f = format
    let a = anonymous
    let b = Array(m.basket)
    let h = m.history
    working = true
    Task {
      defer { working = false }
      do {
        try await Task.detached {
          let data = try Report(t, index: index, anonymous: a, basket: b, history: h).data(f)
          try data.write(to: dest, options: .atomic)
        }.value
        message = word("Saved", "Guardado") + " · " + dest.lastPathComponent
      } catch { m.error = error.localizedDescription }
    }
  }
  var cleanup: some View {
    VStack(alignment: .leading, spacing: 13) {
      Panel {
        VStack(alignment: .leading, spacing: 10) {
          Text(word("Review basket", "Cesta de revisión")).font(.title2.bold())
          Text(
            word(
              "Inspect the selected paths and export a plan. Moving an item to Trash can leave its blocks allocated until Trash is emptied.",
              "Revisa las rutas seleccionadas y exporta un plan. La Papelera puede conservar sus bloques hasta que la vacíes."
            ))
          ForEach(m.basket.sorted { $0.id < $1.id }) { e in
            HStack {
              Text(e.name)
              Spacer()
              Text(bytes(e.allocated))
              Button {
                m.basket.remove(e)
              } label: {
                Image(systemName: "minus.circle")
              }
            }
          }
          HStack {
            Button(word("Recheck metadata", "Revalidar metadatos")) {
              do {
                let changed = try m.basket.filter { try m.index?.unchanged($0) != true }
                message = "\(changed.count) " + word("changed or missing", "con cambios o ausentes")
              } catch { m.error = error.localizedDescription }
            }.disabled(m.basket.isEmpty)
            Button(word("Export review…", "Exportar revisión…")) {
              type = .cleanup
              export()
            }.disabled(working)
          }
        }
      }
      Text(word("Detected candidates", "Candidatos detectados")).font(.headline)
      if m.candidates.isEmpty {
        Text(
          word("No candidates with matching evidence.", "Sin candidatos con evidencia suficiente.")
        ).foregroundStyle(.secondary)
      }
      ForEach(m.candidates) { e in
        Panel {
          VStack(alignment: .leading, spacing: 6) {
            HStack {
              Text(e.name).font(.headline)
              Spacer()
              Text(bytes(e.allocated))
            }
            Text(e.path).textSelection(.enabled)
            Text(risk(e) + " · " + e.evidence).foregroundStyle(
              e.evidence == "cpython-source" ? Color.green : .orange)
            Text(
              e.evidence == "cpython-source"
                ? word(
                  "CPython bytecode with matching source and project manifest. Python can compile the module again.",
                  "Bytecode de CPython con fuente y manifiesto del proyecto. Python puede volver a compilar el módulo."
                )
                : e.kind == .dependencies
                  ? word(
                    "Removing dependencies can break builds. Reinstall with the project's lockfile and package manager.",
                    "Quitarlas puede romper la compilación. Reinstala con el gestor y el lockfile del proyecto."
                  )
                  : word(
                    "A tool may rebuild these files. Verify local changes, running tasks and recovery before removal.",
                    "La herramienta podría regenerarlos. Verifica cambios locales, tareas activas y recuperación antes de retirarlos."
                  )
            ).font(.callout)
            Button(
              m.basket.contains(e)
                ? word("Remove from review", "Quitar de revisión")
                : word("Add to review", "Añadir a revisión")
            ) { if m.basket.contains(e) { m.basket.remove(e) } else { m.basket.insert(e) } }
          }
        }
      }
    }
  }
  var history: some View {
    VStack(alignment: .leading, spacing: 15) {
      Text(word("Available space over time", "Espacio disponible en el tiempo")).font(
        .title2.bold())
      if m.history.isEmpty {
        Text(word("No saved scans", "Sin escaneos guardados"))
      } else {
        Chart(m.history, id: \.date) { scan in
          if let a = scan.available {
            PointMark(x: .value("Date", scan.date), y: .value("GB", Double(a) / 1e9))
              .foregroundStyle(by: .value("Volume", scan.volume))
          }
        }.frame(height: 190)
        ForEach(m.history, id: \.date) { s in
          Panel {
            VStack(alignment: .leading, spacing: 4) {
              Text(s.date.formatted() + " · " + s.volume).font(.headline)
              Text(s.root).textSelection(.enabled)
              Text(
                "\(s.files) " + word("files", "archivos") + " · " + bytes(s.logical) + " · "
                  + String(format: "%.2f s", s.duration))
            }
          }
        }
        Button(word("Erase history…", "Borrar historial…"), role: .destructive) { clear = true }
      }
    }
  }
  var settings: some View {
    VStack(alignment: .leading, spacing: 14) {
      Panel {
        VStack(alignment: .leading, spacing: 10) {
          Text("General").font(.headline)
          Picker(word("Language", "Idioma"), selection: $language) {
            Text("Auto").tag("auto")
            Text("Español").tag("es")
            Text("English").tag("en")
          }
          Picker(word("Appearance", "Apariencia"), selection: $appearance) {
            Text("Auto").tag("auto")
            Text(word("Light", "Clara")).tag("light")
            Text(word("Dark", "Oscura")).tag("dark")
          }
          Picker(word("Units", "Unidades"), selection: $units) {
            Text("GB").tag("GB")
            Text("GiB").tag("GiB")
          }
        }
      }
      Panel {
        VStack(alignment: .leading, spacing: 9) {
          Text(word("Scanning", "Escaneo")).font(.headline)
          Toggle(word("Include hidden items", "Incluir elementos ocultos"), isOn: $hidden)
          Stepper(
            word("Maximum depth", "Profundidad máxima") + " · \(depth)", value: $depth, in: 1...1024
          )
          Text(
            word(
              "Exclude exact names or absolute paths, one per line",
              "Excluir nombres exactos o rutas absolutas, uno por línea"))
          TextEditor(text: $exclude).font(.body.monospaced()).frame(minHeight: 55)
          Text(
            word(
              "One filesystem reader per scan.", "Un lector del sistema de archivos por escaneo.")
          ).font(.caption).foregroundStyle(.secondary)
        }
      }
      Panel {
        VStack(alignment: .leading, spacing: 10) {
          Text(word("Privacy & history", "Privacidad e historial")).font(.headline)
          Toggle(
            word(
              "Relative paths in explorer and overview",
              "Rutas relativas en el explorador y el resumen"), isOn: $relativePaths)
          Toggle(word("Anonymize exports", "Anonimizar exportaciones"), isOn: $anonymous)
          Toggle(word("Store scan summaries", "Guardar resúmenes"), isOn: $keepHistory)
          Picker(word("Retention", "Retención"), selection: $retention) {
            ForEach([7, 30, 90, 365], id: \.self) { Text("\($0) " + word("days", "días")) }
          }.onChange(of: retention) { _, v in
            do {
              try m.ledger?.prune(days: v)
              try m.reloadLedger()
            } catch { m.error = error.localizedDescription }
          }
          Button(word("Erase scan history…", "Borrar historial…")) { clear = true }
          Text(
            word(
              "Access is determined per folder. Denials appear in scan coverage.",
              "macOS evalúa el acceso por carpeta. Los errores aparecen en la cobertura del escaneo."
            ))
          Button(word("Open Full Disk Access settings", "Abrir Acceso total al disco")) {
            if let u = URL(
              string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
            {
              NSWorkspace.shared.open(u)
            }
          }
        }
      }
    }
  }
  var archive: some View {
    VStack(alignment: .leading, spacing: 13) {
      HStack {
        Text(word("Recovery inventory", "Inventario de recuperación")).font(.title2.bold())
        Spacer()
        Button(word("Add record…", "Añadir registro…")) {
          record = ArchiveRecord()
          archiveForm = true
        }
      }
      if m.archives.isEmpty {
        Text(
          word(
            "Record a remote project and its recovery instructions.",
            "Registra un proyecto remoto y sus instrucciones de recuperación.")
        ).foregroundStyle(.secondary)
      }
      ForEach(m.archives) { a in
        Panel {
          VStack(alignment: .leading, spacing: 6) {
            Text(a.name).font(.headline)
            Text(a.repository + " · " + a.visibility)
            Text([a.branch, a.tag, a.commit].filter { !$0.isEmpty }.joined(separator: " · "))
              .textSelection(.enabled)
            Text(a.date.formatted() + " · " + bytes(a.previousBytes))
            Text(a.build)
            Text(a.verification)
            HStack {
              if let url = a.url { Link("GitHub", destination: url) }
              Button(word("Copy clone command", "Copiar comando de clonación")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(a.recovery, forType: .string)
              }
              Button(word("Edit", "Editar")) {
                record = a
                archiveForm = true
              }
            }
          }
        }
      }
    }
  }
  var archiveFields: some View {
    Form {
      TextField(word("Name", "Nombre"), text: $record.name)
      TextField("GitHub (owner/repo)", text: $record.repository)
      Picker(word("Visibility", "Visibilidad"), selection: $record.visibility) {
        Text("Private").tag("Private")
        Text("Public").tag("Public")
      }
      TextField("Commit", text: $record.commit)
      TextField(word("Branch", "Rama"), text: $record.branch)
      TextField("Tag", text: $record.tag)
      DatePicker(
        word("Archive date", "Fecha de archivado"), selection: $record.date,
        displayedComponents: .date)
      TextField(
        word("Previous bytes", "Bytes anteriores"), value: $record.previousBytes, format: .number)
      TextField(word("Build instructions", "Instrucciones de compilación"), text: $record.build)
      TextField(
        word("Verification evidence", "Evidencia de verificación"), text: $record.verification)
      HStack {
        Button(word("Cancel", "Cancelar")) { archiveForm = false }
        Button(word("Save", "Guardar")) {
          do {
            try m.ledger?.save(record)
            try m.reloadLedger()
            archiveForm = false
          } catch { m.error = error.localizedDescription }
        }.disabled(record.url == nil || record.name.isEmpty)
      }
    }.padding(24).frame(width: 450)
  }
  var about: some View {
    VStack(alignment: .leading, spacing: 14) {
      Image(systemName: "chart.pie.fill").font(.system(size: 56)).foregroundStyle(lavender)
      Text("DiskScope").font(.largeTitle.bold())
      Text("Understand your storage. Reclaim your space.")
      Text("v1.0.0-beta.1 · poshoDEV · MIT")
      Text("Day 04 / 30 · macOS 14+ · Apple Silicon")
      Text(
        word(
          "The beta inspects storage locally. APFS snapshots and shared blocks limit physical recovery estimates.",
          "La beta analiza el almacenamiento localmente. Los snapshots y bloques compartidos de APFS limitan las estimaciones de recuperación física."
        ))
      Link(
        "Perrodevs/diskscope", destination: URL(string: "https://github.com/Perrodevs/diskscope")!)
    }
  }
}
