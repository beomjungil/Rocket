import AppKit
import Combine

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
@MainActor final class Entrance: ObservableObject {
  let motion = Motion()
  @Published var spread: CGFloat
  init(_ value: CGFloat) { spread = value }
}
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
@MainActor final class DragPointer: ObservableObject {
  @Published var point = CGPoint.zero
  var sourcePage = 0
}

extension Library {
  func artwork(_ id: String) -> NSImage {
    guard id.hasSuffix("/Calendar.app"), customIcons[id] == nil else { return icon(id) }
    let date = Date()
    let format = DateFormatter()
    format.locale = Locale(
      identifier: RocketLanguage.current.preferredLocalizations.first ?? RocketLanguage.system)
    format.dateFormat = "EEE"
    let weekday = format.string(from: date).uppercased()
    let number = String(Calendar.current.component(.day, from: date))
    let key = "calendar-\(weekday)-\(number)"
    if let hit = icons[key] { return hit }
    let image = NSImage(size: NSSize(width: 128, height: 128), flipped: true) { _ in
      NSColor.white.setFill()
      NSBezierPath(
        roundedRect: NSRect(x: 12, y: 12, width: 104, height: 104), xRadius: 24, yRadius: 24
      ).fill()
      for (text, font, color, y) in [
        (weekday, NSFont.systemFont(ofSize: 18, weight: .semibold), NSColor.systemRed, 18.0),
        (number, .systemFont(ofSize: 63, weight: .light), .black, 32.0),
      ] {
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        (text as NSString).draw(
          at: NSPoint(x: 64 - (text as NSString).size(withAttributes: attrs).width / 2, y: y),
          withAttributes: attrs)
      }
      return true
    }
    icons[key] = image
    return image
  }
}
@MainActor final class Artwork: Surface {
  lazy var plate = NSGlassEffectView()
  let pieces = Surface()
  var images = [NSImageView]()
  var folder = false
  init(_ tile: Tile, _ lib: Library) {
    super.init(frame: .zero)
    folder = tile.folder
    if folder {
      let tint = lib.styles[tile.id]?.tint ?? 0
      if TileStyle.colors.indices.contains(tint), tint > 0 {
        plate.tintColor = TileStyle.colors[tint].withAlphaComponent(0.42)
      }
      addSubview(plate)
    }
    addSubview(pieces)
    for id in folder ? Array(lib.members(tile).prefix(9)) : [tile.id] {
      let v = NSImageView(image: lib.artwork(id))
      v.imageScaling = .scaleAxesIndependently
      pieces.addSubview(v)
      images.append(v)
    }
  }
  required init?(coder: NSCoder) { fatalError() }
  override func layout() {
    super.layout()
    let s = bounds.width
    if folder && plate.superview === self {
      plate.frame = bounds.insetBy(dx: s * 0.09, dy: s * 0.09)
      plate.cornerRadius = s * 0.2
    }
    pieces.frame = bounds
    for (i, v) in images.enumerated() {
      let p = CGPoint(
        x: s * (0.5 + CGFloat(i % 3 - 1) * 0.234), y: s * (0.5 + CGFloat(i / 3 - 1) * 0.234))
      v.frame = folder ? CGRect(center: p, s * 0.228, s * 0.228) : bounds
    }
  }
}
@MainActor final class AppCell: Surface {
  let art: Artwork
  let tile: Tile
  let caption: NSTextField
  private var cross: ActionButton?
  private(set) var badge: NSTextField?
  var activate: () -> Void = {}
  var hold: () -> Void = {}
  var move: ((CGPoint, CGSize, Bool) -> Void)?
  var context: (() -> NSMenu)?
  var side: CGFloat
  var list = false
  var showLabel = true
  var press: CGPoint?
  var dragged = false, held = false
  var task: Task<Void, Never>?
  var tracking: NSTrackingArea?
  init(_ tile: Tile, _ b: Board, _ size: CGFloat) {
    self.tile = tile
    side = size
    art = Artwork(tile, b.library)
    caption = NSTextField(labelWithString: b.library.title(tile))
    super.init(frame: .zero)
    addSubview(art)
    addSubview(caption)
    caption.lineBreakMode = .byTruncatingTail
    caption.font = .systemFont(ofSize: min(15, max(12, size * 0.132)), weight: .medium)
    caption.alignment = .center
    caption.textColor = .white
    let shade = NSShadow()
    shade.shadowColor = .black
    shade.shadowBlurRadius = 3
    shade.shadowOffset = NSSize(width: 0, height: -1)
    caption.shadow = shade
    setAccessibilityElement(true)
    setAccessibilityRole(.button)
    setAccessibilityLabel(caption.stringValue)
  }
  required init?(coder: NSCoder) { fatalError() }
  func update(_ b: Board, editing: Bool, selected: Bool) {
    let marked = b.marked.contains(tile.id)
    fill(.white.withAlphaComponent(selected || marked || b.target == tile.id ? 0.19 : 0), 16)
    let removable = editing && Cleaner.allowed(tile)
    if removable && cross == nil {
      let cross = ActionButton("×", {})
      cross.isBordered = false
      cross.wantsLayer = true
      cross.layer?.backgroundColor = NSColor.darkGray.cgColor
      cross.layer?.cornerRadius = 11
      cross.contentTintColor = .white
      cross.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: tr("Uninstall…"))
      cross.setAccessibilityLabel(String(format: tr("Uninstall %@"), tile.name))
      cross.run = { [tile] in b.review(tile) }
      addSubview(cross)
      self.cross = cross
      needsLayout = true
    }
    cross?.isHidden = !removable
    art.jiggle(editing && !b.reduce && b.drag == nil, tile.id.hashValue)
    alphaValue =
      (b.drag?.id == tile.id || (marked && b.drag.map { b.marked.contains($0.id) } == true))
      ? 0.25 : 1
    let running = AppStatus.shared.showRunning && AppStatus.shared.running.contains(tile.id)
    let unseen = b.library.unseen.contains(tile.id)
    if badge == nil && (marked || unseen || running) {
      let dot = NSTextField(labelWithString: "")
      dot.alignment = .center
      addSubview(dot)
      badge = dot
      needsLayout = true
    }
    badge?.stringValue = marked ? "☑" : b.library.unseen.contains(tile.id) || running ? "●" : ""
    badge?.textColor = unseen ? .systemCyan : .white
    badge?.font = .systemFont(ofSize: marked ? 19 : 9)
    setAccessibilitySelected(selected || marked)
  }
  override func layout() {
    super.layout()
    let p = CGPoint(x: list ? 24 : bounds.midX, y: bounds.midY - (showLabel && !list ? 9 : 0))
    art.frame = CGRect(center: p, side, side)
    cross?.frame = CGRect(center: CGPoint(x: p.x - side * 0.35, y: p.y - side * 0.36), 22, 22)
    badge?.frame = CGRect(center: CGPoint(x: p.x + side * 0.37, y: p.y + side * 0.36), 24, 23)
    caption.isHidden = !showLabel
    caption.frame =
      list
      ? NSRect(x: 56, y: p.y - 9, width: bounds.width - 65, height: 20)
      : NSRect(x: 0, y: p.y + side / 2, width: bounds.width, height: 18)
  }
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard !isHidden, alphaValue > 0.02, frame.contains(point) else { return nil }
    if let cross, !cross.isHidden && cross.frame.contains(convert(point, from: superview)) {
      return cross
    }
    return self
  }
  override func accessibilityPerformPress() -> Bool {
    activate()
    return true
  }
  override func menu(for event: NSEvent) -> NSMenu? { context?() }
  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    guard tracking == nil else { return }
    let next = NSTrackingArea(
      rect: .zero, options: [.inVisibleRect, .mouseEnteredAndExited, .activeInKeyWindow],
      owner: self)
    tracking = next
    addTrackingArea(next)
  }
  override func mouseEntered(with event: NSEvent) { hover(true) }
  override func mouseExited(with event: NSEvent) { hover(false) }
  private func hover(_ on: Bool) {
    guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
    NSAnimationContext.runAnimationGroup { ctx in
      ctx.duration = 0.14
      let amount = on ? -side * 0.0225 : 0
      art.animator().frame = CGRect(center: art.frame.center, side - amount * 2, side - amount * 2)
    }
  }
  override func mouseDown(with event: NSEvent) {
    press = event.locationInWindow
    dragged = false
    held = false
    task?.cancel()
    task = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .milliseconds(550))
      guard !Task.isCancelled, let self, self.press != nil, self.window != nil else { return }
      self.held = true
      self.hold()
    }
  }
  private func drag(_ event: NSEvent, _ end: Bool) {
    guard let press else { return }
    let p = event.locationInWindow
    let d = CGSize(width: p.x - press.x, height: press.y - p.y)
    guard dragged || hypot(d.width, d.height) > 5 else { return }
    task?.cancel()
    dragged = true
    move?(p, d, end)
  }
  override func mouseDragged(with event: NSEvent) { drag(event, false) }
  override func mouseUp(with event: NSEvent) {
    task?.cancel()
    drag(event, true)
    if press != nil && !dragged && !held
      && bounds.contains(convert(event.locationInWindow, from: nil))
    {
      activate()
    }
    press = nil
  }
}

extension Board {
  func extract(_ tile: Tile) {
    guard let group else { return }
    let apps = batch(tile)
    let ids = Set(apps.map(\.id))
    update { layout in
      layout.change(group) { $0.apps.removeAll { ids.contains($0) } }
      for app in apps.reversed() { layout.insert(app, page: page, at: 0) }
      layout.clean(library.catalog)
    }
  }
  func menu(_ tile: Tile, compact: CompactModel? = nil) -> NSMenu {
    let menu = NSMenu()
    func add(_ key: String, _ action: @escaping () -> Void) {
      menu.addItem(MenuAction(tr(key), action))
    }
    if let compact {
      add(compact.editing ? "Done" : "Edit Apps") { compact.editing.toggle() }
    } else {
      add("Customize…") { self.customizing = tile }
      if query.isEmpty { add("Edit Apps") { self.organize(true) } }
      if !tile.folder {
        add("Hide") {
          let ids = Set(self.batch(tile).map(\.id))
          self.update { $0.hide(ids, catalog: self.library.catalog) }
        }
      }
      if group != nil && folder?.rule == nil { add("Move Out of Folder") { self.extract(tile) } }
      if normal {
        let pages = NSMenu()
        for p in 0...count where p != page {
          pages.addItem(
            MenuAction(p == count ? tr("New Page") : String(p + 1)) {
              self.move(tile, page: p, index: 0)
            })
        }
        menu.addItem(withTitle: tr("Move to Page"), action: nil, keyEquivalent: "").submenu = pages
        if tile.folder {
          add("Rename") {
            self.open(tile)
            self.editing = true
          }
          if let rule = tile.rule {
            add("Remove Smart Folder") {
              self.update { $0.setSmart(rule, enabled: false, page: self.page) }
            }
          } else {
            add("Ungroup") {
              self.update { l in
                guard let i = l.pages[self.page].firstIndex(of: tile) else { return }
                l.pages[self.page].remove(at: i)
                for id in tile.apps.reversed() {
                  if let app = self.library.catalog[id] { l.insert(app, page: self.page, at: i) }
                }
              }
            }
          }
        }
      }
    }
    if !tile.folder {
      add("Show in Finder") {
        self.close()
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: tile.id)])
      }
      if Cleaner.allowed(tile) {
        menu.addItem(.separator())
        add("Uninstall…") { self.review(tile) }
      }
    }
    return menu
  }
}

extension FolderPagePosition {
  func collapseOffset(_ page: Int, width: CGFloat, expansion: CGFloat) -> CGFloat {
    let open = FolderPagePosition(current: current, expanded: true)
    let shut = FolderPagePosition(current: current, expanded: false)
    return mix(CGFloat(shut.distance(page)), CGFloat(open.distance(page)), expansion) * width
  }
}
