import DiskCore
import SwiftUI

struct Rows: View {
  var entries: [Entry], chosen: Entry?, action: (Entry) -> Void, drill: (Entry) -> Void
  var categoryColors = false
  var body: some View {
    LazyVStack(spacing: 1) {
      ForEach(Array(entries.enumerated()), id: \.element.id) { n, e in
        HStack(spacing: 9) {
          Image(systemName: e.dir ? "folder.fill" : "doc").foregroundStyle(
            categoryColors ? e.kind.color : palette[n % palette.count]
          ).frame(width: 20)
          VStack(alignment: .leading) {
            Text(e.name).lineLimit(1)
            if !e.detail.isEmpty {
              Text(e.detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
          }
          Spacer()
          Text(bytes(e.logical)).monospacedDigit().foregroundStyle(.secondary)
          if e.dir {
            Button {
              drill(e)
            } label: {
              Image(systemName: "chevron.right")
            }.buttonStyle(.borderless).accessibilityLabel(word("Explore", "Explorar"))
          }
        }.padding(.horizontal, 9).padding(.vertical, 6)
          .background(
            chosen?.id == e.id ? lavender.opacity(0.19) : .clear,
            in: RoundedRectangle(cornerRadius: 6)
          )
          .contentShape(Rectangle()).onTapGesture(count: 2) { drill(e) }.onTapGesture { action(e) }
          .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
          .accessibilityAction { action(e) }
          .contextMenu {
            Button(
              e.dir
                ? word("Open folder in Finder", "Abrir carpeta en Finder")
                : word("Show in Finder", "Mostrar en Finder")
            ) { reveal(e) }
            if e.dir { Button(Page.explorer.title) { drill(e) } }
          }
      }
    }
  }
}
struct Explorer: View {
  @EnvironmentObject var m: Model
  let index: ScanIndex
  @AppStorage("rings") var depth = 3
  @State var offset = 0
  @State var segments = [Segment]()
  @State var rows = [Entry]()
  @AppStorage("mapCategoryColors") var categoryColors = false
  @State var hovered: Segment?
  var root: Entry? { m.trail.last }
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Button {
          if m.trail.count > 1 { m.enter(m.trail[m.trail.count - 2]) }
        } label: {
          Image(systemName: "arrow.up")
        }.disabled(m.trail.count < 2)
        ScrollView(.horizontal) {
          HStack(spacing: 5) {
            ForEach(m.trail) { e in
              Button(e.name.isEmpty ? "/" : e.name) { m.enter(e) }.buttonStyle(.plain)
              if e.id != root?.id { Image(systemName: "chevron.right").font(.caption2) }
            }
          }
        }.scrollIndicators(.hidden)
        Spacer()
        Picker(word("Color", "Color"), selection: $categoryColors) {
          Text(word("Branch", "Rama")).tag(false)
          Text(word("Category", "Categoría")).tag(true)
        }.fixedSize()
        Picker(word("Rings", "Anillos"), selection: $depth) {
          ForEach(1...4, id: \.self) { Text(String($0)) }
        }.fixedSize()
      }.padding(.horizontal, 20).padding(.top, 14)
      Divider()
      HSplitView {
        VStack(spacing: 7) {
          if let root {
            RingMap(
              root: root, segments: segments, depth: depth, selected: m.selected,
              categoryColors: categoryColors, hovered: $hovered,
              select: { m.selected = $0 }, drill: m.enter
            )
            .frame(minHeight: 230, maxHeight: .infinity)
          }
          HStack {
            Circle().fill(
              hovered.map {
                $0.remainder
                  ? Color.gray
                  : (categoryColors ? $0.entry.kind.color : palette[$0.branch % palette.count])
              } ?? lavender
            ).frame(width: 7, height: 7)
            Text(
              hovered.map {
                $0.remainder
                  ? word("Small items", "Elementos pequeños")
                  : $0.entry.name + " · " + $0.entry.kind.title + " · " + bytes($0.entry.logical)
              }
                ?? (categoryColors
                  ? word("Logical size by category", "Tamaño lógico por categoría")
                  : word("Logical size by branch", "Tamaño lógico por rama")))
            Spacer()
            Text(word("Double-click to explore", "Doble clic para explorar"))
          }.font(.caption).foregroundStyle(.secondary).padding(.horizontal, 12)
          Divider()
          ScrollView {
            Rows(
              entries: rows, chosen: m.selected, action: { m.selected = $0 }, drill: m.enter,
              categoryColors: categoryColors)
          }.frame(minHeight: 95, idealHeight: 150, maxHeight: 205)
          HStack {
            Button {
              offset = max(0, offset - 100)
            } label: {
              Image(systemName: "chevron.left")
            }.disabled(offset == 0)
            Text("\(offset+min(1,rows.count))–\(offset+rows.count)")
            Button {
              offset += 100
            } label: {
              Image(systemName: "chevron.right")
            }.disabled(rows.count < 100)
          }.controlSize(.small).font(.caption)
        }.padding(12).frame(minWidth: 320)
        ScrollView { if let e = m.selected { Inspector(entry: e, parentSize: root?.logical ?? 0) } }
          .frame(minWidth: 195, idealWidth: 228, maxWidth: 300)
      }
    }.onChange(of: root?.id) { _, _ in
      offset = 0
      hovered = nil
    }
    .task(id: "\(ObjectIdentifier(index))-\(root?.id ?? -1)-\(depth)-\(offset)") {
      guard let root else { return }
      let limitDepth = depth
      let pageOffset = offset
      do {
        let (r, s) = try await Task.detached {
          (
            try index.children(root.id, limit: 100, offset: pageOffset),
            try index.rings(root, depth: limitDepth)
          )
        }.value
        try Task.checkCancellation()
        rows = r
        segments = s
      } catch { if !(error is CancellationError) { m.error = error.localizedDescription } }
    }
  }
}
struct RingMap: View {
  var root: Entry, segments: [Segment], depth: Int, selected: Entry?
  var categoryColors: Bool
  @Binding var hovered: Segment?
  var select: (Entry) -> Void, drill: (Entry) -> Void
  func position(_ p: CGPoint, _ size: CGSize) -> Segment? {
    let dx = p.x - size.width / 2
    let dy = p.y - size.height / 2
    let radius = min(size.width, size.height) * 0.47
    let r = hypot(dx, dy) / radius
    guard r >= 0.26 && r < 1 else { return nil }
    let ring = Int((r - 0.26) / 0.74 * Double(depth))
    let fraction = (atan2(dy, dx) / (2 * .pi) + 1.25).truncatingRemainder(dividingBy: 1)
    return segments.first { $0.ring == ring && fraction >= $0.low && fraction < $0.high }
  }
  var body: some View {
    GeometryReader { g in
      ZStack {
        Canvas { ctx, size in
          let c = CGPoint(x: size.width / 2, y: size.height / 2)
          let r = min(size.width, size.height) * 0.47
          let band = r * 0.74 / Double(depth)
          for s in segments {
            let a = Angle.degrees(s.low * 360 - 90)
            let b = Angle.degrees(s.high * 360 - 90)
            let ri = r * 0.26 + band * Double(s.ring) + 1
            let ro = ri + band - 2
            var path = Path()
            path.addArc(center: c, radius: ro, startAngle: a, endAngle: b, clockwise: false)
            path.addArc(center: c, radius: ri, startAngle: b, endAngle: a, clockwise: true)
            path.closeSubpath()
            let color =
              s.remainder
              ? Color.gray
              : (categoryColors ? s.entry.kind.color : palette[s.branch % palette.count])
            ctx.fill(path, with: .color(color.opacity(1 - Double(s.ring) * 0.13)))
            ctx.stroke(path, with: .color(.black.opacity(0.38)), lineWidth: 1.2)
            if s.id == hovered?.id || (!s.remainder && s.entry.id == selected?.id) {
              ctx.stroke(path, with: .color(.white), lineWidth: 2.5)
            }
          }
        }.accessibilityLabel(word("Storage map", "Mapa de almacenamiento"))
        VStack(spacing: 3) {
          Image(systemName: "internaldrive").foregroundStyle(lavender)
          Text(root.name.isEmpty ? "/" : root.name).lineLimit(1).font(.caption2).foregroundStyle(
            .secondary)
          Text(bytes(root.logical)).font(.callout.bold()).minimumScaleFactor(0.6)
        }.frame(width: min(g.size.width, g.size.height) * 0.23).allowsHitTesting(false)
      }.contentShape(Rectangle())
        .onContinuousHover { phase in
          switch phase {
          case .active(let p): hovered = position(p, g.size)
          case .ended: hovered = nil
          }
        }
        .gesture(
          SpatialTapGesture(count: 2).exclusively(before: SpatialTapGesture()).onEnded { value in
            switch value {
            case .first(let v): if let s = position(v.location, g.size) { drill(s.entry) }
            case .second(let v): select(position(v.location, g.size)?.entry ?? root)
            }
          })
    }
  }
}
struct Inspector: View {
  @EnvironmentObject var m: Model
  var entry: Entry, parentSize: Int64
  var body: some View {
    VStack(alignment: .leading, spacing: 13) {
      Label(word("Inspector", "Inspector"), systemImage: "sidebar.right").font(
        .caption.weight(.semibold)
      ).foregroundStyle(.secondary)
      Image(systemName: entry.dir ? "folder.fill" : "doc.fill").font(.system(size: 34))
        .foregroundStyle(lavender)
      Text(entry.name).font(.title3.bold()).textSelection(.enabled)
      Text(bytes(entry.logical)).font(.title.bold())
      if parentSize > 0 {
        Text(
          (Double(entry.logical) / Double(parentSize)).formatted(
            .percent.precision(.fractionLength(1))) + " "
            + word("of this folder", "de esta carpeta")
        ).foregroundStyle(.secondary)
      }
      Divider()
      item(word("Allocated", "Asignado"), bytes(entry.allocated))
      item(word("Files / folders", "Archivos / carpetas"), "\(entry.files) / \(entry.folders)")
      item(
        word("Modified", "Modificado"), entry.date.formatted(date: .abbreviated, time: .shortened))
      item(word("Category", "Categoría"), entry.kind.title)
      item(word("Risk", "Riesgo"), risk(entry))
      Text(m.displayPath(entry.path)).font(.caption.monospaced()).foregroundStyle(.secondary)
        .textSelection(.enabled).lineLimit(5)
      Button(
        entry.dir
          ? word("Open folder in Finder", "Abrir carpeta en Finder")
          : word("Show in Finder", "Mostrar en Finder")
      ) { reveal(entry) }
      if entry.dir { Button(word("Explore folder", "Explorar carpeta")) { m.enter(entry) } }
      Button(
        m.basket.contains(entry)
          ? word("Remove from review", "Quitar de revisión")
          : word("Add to review", "Añadir a revisión")
      ) {
        if m.basket.contains(entry) { m.basket.remove(entry) } else { m.basket.insert(entry) }
      }
    }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
  }
  func item(_ label: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(label).font(.caption).foregroundStyle(.secondary)
      Text(value).font(.callout)
    }
  }
}
func risk(_ e: Entry) -> String {
  if e.evidence == "cpython-source" {
    return word("Green · Source present", "Verde · Fuente presente")
  }
  if [.protected, .documents, .media, .models, .source].contains(e.kind) {
    return word("Red · Protected", "Rojo · Protegido")
  }
  if e.evidence == "cache-location" {
    return word("Yellow · Inspect contents", "Amarillo · Revisar contenido")
  }
  if !e.evidence.isEmpty {
    return word("Yellow · Project artifact", "Amarillo · Artefacto del proyecto")
  }
  return word("Gray · Unverified", "Gris · Sin verificar")
}
