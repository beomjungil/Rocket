import SwiftUI

struct FolderGeometry {
  let side: CGFloat
  static func side(forHeight height: CGFloat) -> CGFloat {
    min(552, height * 0.65, max(150, (height * 0.79 - 152) / 0.9))
  }
  var grid: CGSize { CGSize(width: side, height: side * 0.9) }
  // Padding belongs to each page. Clip only at the outer plate.
  var viewport: CGSize { CGSize(width: grid.width + 36, height: grid.height + 36) }
}

struct Metrics {
  let area: CGSize
  let folder: Bool
  var columns = 7, lines = 5
  var scale: CGFloat = 1
  var spacing: CGFloat = 1
  var cols: Int { folder ? 3 : columns }
  var rows: Int { folder ? 3 : lines }
  var w: CGFloat { area.width / CGFloat(cols) }
  var h: CGFloat { area.height / CGFloat(rows) }
  var icon: CGFloat {
    let base = min(132, w / spacing * 0.72, h / spacing * 0.76, h / spacing - 17)
    return max(12, min(base * scale, w * 0.92, h - 19))
  }
  func center(_ i: Int) -> CGPoint {
    CGPoint(x: (CGFloat(i % cols) + 0.5) * w, y: (CGFloat(i / cols) + 0.5) * h)
  }
  func folderOrigin(_ index: Int) -> CGSize {
    let point = center(index)
    return CGSize(width: point.x - area.width / 2, height: point.y - area.height / 2 - 9)
  }
  func travel(_ index: Int, spread: CGFloat) -> CGSize {
    let point = center(index)
    return CGSize(
      width: (point.x - area.width / 2) * 0.20 * spread,
      height: (point.y - area.height / 2) * 0.20 * spread)
  }
  func slot(_ p: CGPoint) -> Int? {
    guard CGRect(origin: .zero, size: area).contains(p) else { return nil }
    return Int(p.y / h) * cols + Int(p.x / w)
  }
}
struct Icon: View {
  @Environment(\.calendar) private var calendar
  let tile: Tile
  let side: CGFloat
  @ObservedObject var lib: Library
  var source: CGSize? = nil
  var viewport: CGSize? = nil
  var previewTint: Int? = nil
  var body: some View {
    if tile.folder {
      ZStack {
        // Keep the very same glass surface mounted while the folder is open.
        FolderPlate(icon: side, viewport: viewport, tint: previewTint ?? lib.styles[tile.id]?.tint ?? 0)
          .offset(
            x: viewport == nil ? 0 : -(source?.width ?? 0),
            y: viewport == nil ? 0 : -(source?.height ?? 0))
        if source == nil {
          ForEach(Array(lib.members(tile).prefix(9).enumerated()), id: \.element) { i, id in
            appIcon(id, side: side * 0.228)
              .offset(x: CGFloat(i % 3 - 1) * side * 0.234, y: CGFloat(i / 3 - 1) * side * 0.234)
          }
        }
      }.frame(width: side, height: side)
    } else {
      appIcon(tile.id, side: side)
    }
  }

  @ViewBuilder private func appIcon(_ id: String, side: CGFloat) -> some View {
    if id.hasSuffix("/Calendar.app") && lib.customIcons[id] == nil {
      TimelineView(.periodic(from: .now, by: 60)) { tick in
        VStack(spacing: -side * 0.055) {
          Text(tick.date, format: .dateTime.weekday(.abbreviated)).textCase(.uppercase)
            .font(.system(size: side * 0.139, weight: .semibold)).foregroundStyle(.red)
          Text(calendar.component(.day, from: tick.date), format: .number)
            .font(.system(size: side * 0.49, weight: .light))
            .foregroundStyle(.black)
        }.frame(width: side * 0.808, height: side * 0.808)
          .background(.white, in: .rect(cornerRadius: side * 0.188)).shadow(
            color: .black.opacity(0.25), radius: min(2, side * 0.02), y: min(2, side * 0.02)
          )
          .frame(width: side, height: side)
      }
    } else {
      Image(nsImage: lib.icon(id)).resizable().interpolation(.high).frame(
        width: side, height: side)
    }
  }
}
struct Cell: View {
  let b: Board
  let tile: Tile
  var displayName: String
  let m: Metrics
  let active: Bool
  let source: CGSize?
  let viewport: CGSize?
  var thumbnail: CGFloat = 0
  var organizing = false
  var marked = false
  @State private var hover = false
  @State private var edgeTask: Task<Void, Never>?
  var body: some View {
    VStack(spacing: 0) {
      Icon(
        tile: tile, side: m.icon, lib: b.library, source: source,
        viewport: viewport
      )
      .animation(.easeOut(duration: 0.14)) {
        $0.scaleEffect(
          b.reduce || source != nil ? 1 : b.target == tile.id ? 1.12 : hover ? 1.045 : 1)
      }
      .overlay {
        if !tile.folder && thumbnail == 0 { AppIndicators(path: tile.id).allowsHitTesting(false) }
      }
      .modifier(Wiggle(on: organizing && !b.reduce && b.drag == nil, seed: tile.id.hashValue))
      HStack(spacing: 5) {
        if b.library.unseen.contains(tile.id) { Circle().fill(.cyan).frame(width: 7, height: 7) }
        Text(displayName).font(.system(size: min(15, max(12, m.icon * 0.132)), weight: .medium))
          .lineLimit(1)
          .shadow(color: .black.opacity(0.9), radius: 2, y: 1)
      }.frame(maxWidth: m.w - 8).frame(height: 18).opacity(thumbnail > 0 ? 0 : 1)
        .blur(radius: viewport == nil ? 0 : 12)
    }
    .frame(width: m.w - 4, height: min(m.h - 2, m.icon + 30))
    .background(
      RoundedRectangle(cornerRadius: 20).fill(
        .white.opacity(active || marked || b.target == tile.id ? 0.19 : 0))
    )
    .contentShape(Rectangle())
    .opacity(
      b.drag?.id == tile.id || (marked && b.drag.map { b.marked.contains($0.id) } == true)
        ? 0.25 : 1
    )
    .overlay {
      if marked {
        Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette)
          .foregroundStyle(.white, Color.accentColor).font(.title2)
          .offset(x: m.icon * 0.35, y: m.icon * 0.34 - 9).allowsHitTesting(false)
      }
    }
    .accessibilityAddTraits(marked ? .isSelected : [])
    .onHover { hover = $0 }
    .onTapGesture {
      guard b.pending == nil, b.drag == nil else { return }
      if b.organizing && !tile.folder { b.toggleSelection(tile) } else { b.open(tile) }
    }
    .simultaneousGesture(
      LongPressGesture(minimumDuration: 0.55, maximumDistance: 5).onEnded { _ in
        if b.drag == nil { b.organize(true) }
      }
    )
    .accessibilityAddTraits(.isButton)
    .accessibilityAction {
      if organizing && !tile.folder { b.toggleSelection(tile) } else { b.open(tile) }
    }
    .gesture(
      DragGesture(minimumDistance: 6, coordinateSpace: .named("grid"))
        .onChanged { v in
          guard b.query.isEmpty, b.pending == nil, b.folder?.rule == nil else { return }
          if b.drag == nil {
            if !marked { b.marked.removeAll() }
            edgeTask?.cancel()
            edgeTask = nil
            b.pointer.sourcePage = b.current
            b.drag = tile
          }
          b.pointer.point = v.location
          let target = groupTarget(v.location)?.id
          if target != b.target { b.target = target }
          let x = v.location.x
          let direction = x < 0 ? -1 : x > m.area.width ? 1 : 0
          if direction == 0 {
            edgeTask?.cancel()
            edgeTask = nil
          } else if edgeTask == nil {
            edgeTask = Task { @MainActor in
              try? await Task.sleep(for: .milliseconds(430))
              if !Task.isCancelled && b.drag?.id == tile.id { b.go(b.current + direction) }
            }
          }
        }.onEnded { v in
          edgeTask?.cancel()
          edgeTask = nil
          guard b.drag != nil else { return }
          b.drag = nil
          b.target = nil
          if let i = m.slot(v.location) {
            b.move(tile, page: b.page, index: i, onto: groupTarget(v.location))
          } else if b.group != nil {
            extract()
          }
        }
    )
    .overlay {
      if organizing && Cleaner.allowed(tile) {
        Button {
          b.review(tile)
        } label: {
          Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
            .frame(width: 22, height: 22).background(.regularMaterial, in: Circle()).overlay(
              Circle().stroke(.white.opacity(0.4), lineWidth: 0.6))
        }.buttonStyle(.plain).accessibilityLabel(String(format: tr("Uninstall %@"), tile.name))
          .offset(x: -m.icon * 0.35, y: -m.icon * 0.36 - 9)
      }
    }
    .contextMenu {
      Button(tr("Customize…", "사용자화…")) { b.customizing = tile }
      if b.query.isEmpty { Button(tr("Edit Apps", "앱 편집")) { b.organize(true) } }
      if !tile.folder {
        Button(tr("Hide")) {
          let ids = Set(b.batch(tile).map(\.id))
          b.update { $0.hide(ids, catalog: b.library.catalog) }
        }
        if Cleaner.allowed(tile) {
          Button(tr("Uninstall…", "앱 삭제…"), role: .destructive) {
            b.review(tile)
          }
          Divider()
        }
        Button(tr("Show in Finder", "Finder에서 보기")) {
          b.close()
          NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: tile.id)])
        }
      }
      if b.group != nil && b.folder?.rule == nil {
        Button(tr("Move Out of Folder", "폴더에서 꺼내기")) { extract() }
      }
      if b.normal {
        Menu(tr("Move to Page", "페이지로 이동")) {
          ForEach(0..<b.count, id: \.self) { p in
            Button("\(p+1)") { b.move(tile, page: p, index: 0) }.disabled(p == b.page)
          }
          Button(tr("New Page", "새 페이지")) { b.move(tile, page: b.count, index: 0) }
        }
        if tile.folder {
          Button(tr("Rename", "이름 변경")) {
            b.open(tile)
            b.editing = true
          }
          if let rule = tile.rule {
            Button(tr("Remove Smart Folder", "스마트 폴더 제거")) {
              b.update { $0.setSmart(rule, enabled: false, page: b.page) }
            }
          } else {
            Button(tr("Ungroup", "폴더 풀기")) {
              b.update { layout in
                guard let i = layout.pages[b.page].firstIndex(of: tile) else { return }
                layout.pages[b.page].remove(at: i)
                layout.styles[tile.id] = nil
                for id in tile.apps.reversed() {
                  if let app = b.library.catalog[id] { layout.insert(app, page: b.page, at: i) }
                }
              }
            }
          }
        }
      }
    }
  }
  func extract() {
    guard let group = b.group else { return }
    let batch = b.batch(tile)
    let ids = Set(batch.map(\.id))
    b.update { layout in
      layout.change(group) { $0.apps.removeAll { ids.contains($0) } }
      for app in batch.reversed() { layout.insert(app, page: b.page, at: 0) }
      layout.clean(b.library.catalog)
    }
  }
  func groupTarget(_ p: CGPoint) -> Tile? {
    guard !tile.folder, b.normal, let i = m.slot(p), b.tiles(b.page).indices.contains(i) else {
      return nil
    }
    let c = m.center(i)
    let t = b.tiles(b.page)[i]
    return t.rule == nil && t.id != tile.id && !b.marked.contains(t.id)
      && hypot(c.x - p.x, c.y - 9 - p.y) < m.icon * 0.33 ? t : nil
  }
}

// Only this transform subscribes to high-frequency trackpad events.
struct Sliding: ViewModifier {
  @ObservedObject var slide: Slide
  let enabled: Bool
  func body(content: Content) -> some View { content.offset(x: enabled ? slide.x : 0) }
}
@MainActor final class Entrance: ObservableObject {
  @Published var spread: CGFloat
  init(_ value: CGFloat) { spread = value }
}
// Keep the blur filter bounded to the cell rather than a screen-sized texture.
struct CellMotion: ViewModifier {
  @ObservedObject var entrance: Entrance
  let m: Metrics
  let index: Int
  let thumbnail: CGFloat
  func body(content: Content) -> some View {
    let t = entrance.spread
    let collapsed = thumbnail > 0
    let ratio = collapsed ? thumbnail * 0.228 / m.icon : 1
    let point = m.center(index)
    let mini = CGPoint(
      x: m.area.width / 2 + CGFloat(index % 3 - 1) * thumbnail * 0.234,
      y: m.area.height / 2 + CGFloat(index / 3 - 1) * thumbnail * 0.234 + 9 * ratio)
    content
      .blur(radius: min(11, m.icon * 0.085) * t)
      .scaleEffect((1 + 0.16 * t) * ratio)
      .position(collapsed ? mini : point)
      .offset(m.travel(index, spread: t))
  }
}
// Page zero stays parked one viewport to the left, even several pages into a folder.
// During collapse the outgoing page exits right as the preview slides into place.
struct FolderPagePosition {
  let current: Int
  let expanded: Bool
  func distance(_ p: Int) -> Int {
    if !expanded && current > 0 {
      if p == 0 { return 0 }
      if p == current { return 1 }
    }
    return p == 0 && current > 1 ? -1 : p - current
  }
  func visible(_ p: Int) -> Bool {
    if p == 0 && current > 1 { return !expanded }
    if !expanded && current > 0 { return p == current || p == 0 }
    return true
  }
}
// Interpolate the page index and glass width separately. A fixed page stride
// leaves a gap between pages as the folder contracts around them.
struct FolderPageOffset: GeometryEffect {
  var distance: CGFloat
  var width: CGFloat
  var animatableData: AnimatablePair<CGFloat, CGFloat> {
    get { AnimatablePair(distance, width) }
    set {
      distance = newValue.first
      width = newValue.second
    }
  }
  func effectValue(size: CGSize) -> ProjectionTransform {
    ProjectionTransform(CGAffineTransform(translationX: distance * width, y: 0))
  }
}

struct FolderPlate: View {
  let icon: CGFloat
  var viewport: CGSize? = nil
  var tint = 0
  var size: CGSize { viewport ?? CGSize(width: icon * 0.82, height: icon * 0.82) }
  var shape: RoundedRectangle {
    RoundedRectangle(cornerRadius: viewport == nil ? icon * 0.20 : 48, style: .continuous)
  }
  var body: some View {
    Color.clear.frame(width: size.width, height: size.height)
      .glassEffect(
        tint == 0 ? .regular : .regular.tint(TileStyle.colors[tint].opacity(0.42)), in: shape)
  }
}

struct GridView: View {
  @ObservedObject var b: Board
  let m: Metrics
  var folder: Tile? = nil
  var thumbnail: CGFloat = 0
  var body: some View {
    let active = m.folder == (b.group != nil)
    let page = m.folder ? b.sub : b.page
    let apps = m.folder ? b.items : b.results
    let capacity = m.folder ? 9 : b.layout.capacity
    let home = !m.folder && b.query.isEmpty
    let total = home ? b.layout.pages.count : (apps.count + capacity - 1) / capacity
    let span =
      thumbnail > 0
      ? FolderPlate(icon: thumbnail).size.width : FolderGeometry(side: m.area.width).viewport.width
    let viewport =
      b.expanded ? FolderGeometry(side: FolderGeometry.side(forHeight: b.height)).viewport : nil
    let turn = FolderPagePosition(current: page, expanded: b.expanded || b.reduce)
    ZStack {
      ZStack {
        ForEach(0..<total, id: \.self) { p in
          if abs(p - page) <= 1 || (active && b.drag != nil && p == b.pointer.sourcePage)
            || (m.folder && p == 0)
          {
            let tiles =
              home ? b.layout.pages[p] : Array(apps.dropFirst(p * capacity).prefix(capacity))
            ZStack(alignment: .topLeading) {
              ForEach(Array(tiles.enumerated()), id: \.element.id) { i, t in
                let moving = !m.folder && b.group == t.id
                Cell(
                  b: b, tile: t, displayName: b.library.title(t), m: m,
                  active: active && p == page && b.selected == i,
                  source: moving ? m.folderOrigin(i) : nil,
                  viewport: moving ? viewport : nil, thumbnail: thumbnail,
                  organizing: b.organizing && active && p == page && b.pending == nil,
                  marked: b.marked.contains(t.id)
                )
                .modifier(
                  CellMotion(
                    entrance: p == page && active ? b.entrance : b.stationary, m: m, index: i,
                    thumbnail: thumbnail)
                )
                .blur(radius: !m.folder && !moving && b.expanded ? 12 : 0)
                .zIndex(moving ? 1 : 0)
              }
            }.frame(width: m.area.width, height: m.area.height)
              .opacity(!m.folder || turn.visible(p) ? 1 : 0)
              .modifier(
                FolderPageOffset(
                  distance: CGFloat(m.folder ? turn.distance(p) : p - page),
                  width: m.folder ? span : b.width)
              )
              .allowsHitTesting(p == page || b.drag != nil)
              .transition(.identity)
          }
        }
      }.modifier(Sliding(slide: b.slide, enabled: active))
      if active, let tile = b.drag {
        Icon(tile: tile, side: m.icon * 1.07, lib: b.library)
          .overlay(alignment: .topTrailing) {
            if b.marked.count > 1 && b.marked.contains(tile.id) {
              Text(String(b.marked.count)).font(.headline).padding(8).background(
                Color.accentColor, in: Circle())
            }
          }.shadow(radius: 10).modifier(DragPosition(pointer: b.pointer))
          .allowsHitTesting(false)
      }
    }.frame(width: m.area.width, height: m.area.height).coordinateSpace(name: "grid")
  }
}

private struct Wiggle: ViewModifier {
  let on: Bool
  let seed: Int
  @ViewBuilder func body(content: Content) -> some View {
    // Remove the animation host entirely when editing stops. A repeatForever
    // transaction can otherwise keep rotating even after its state resets.
    if on {
      let sign = seed.isMultiple(of: 2) ? 1.0 : -1.0
      content.phaseAnimator([-1.65, 1.65]) { icon, degrees in
        icon.rotationEffect(.degrees(degrees * sign))
      } animation: { _ in
        .easeInOut(duration: 0.115 + Double(seed.magnitude % 5) * 0.006)
      }
    } else {
      content
    }
  }
}

// Keep mouse-move updates local to the floating icon.
@MainActor final class DragPointer: ObservableObject {
  @Published var point = CGPoint.zero
  var sourcePage = 0
}

private struct DragPosition: ViewModifier {
  @ObservedObject var pointer: DragPointer
  func body(content: Content) -> some View { content.position(pointer.point) }
}
