import AppKit
import Combine

@MainActor final class LauncherView: Surface {
  let b: Board
  let home = Surface(), folders = Surface(), chrome = Surface(), maskView = Surface()
  let query = AppSearchField(tr("Search"), size: 16), rename = Input("", size: 28)
  let bar = NSGlassEffectView()
  let dots = NSGlassEffectView(), subdots = NSGlassEffectView()
  let done = ActionButton(tr("Done"), {})
  let pageMotion = Motion(), morph = Motion()
  var expanded: CGFloat = 0
  var currentFolder: String?
  var activePlate: NSGlassEffectView?
  var rootCells = [Int: [AppCell]](), folderCells = [Int: [AppCell]]()
  // A small pool covers back-swipes and search refinements without keeping
  // the entire application catalog mounted. Folder cells have a different size.
  private var spareCells = [String: AppCell]()
  private func recycle(_ cells: [AppCell]) {
    for cell in cells {
      cell.removeFromSuperview()
      guard !cell.tile.folder, cell.press == nil else { continue }
      if spareCells.count >= b.layout.capacity * 2, let key = spareCells.keys.first {
        spareCells.removeValue(forKey: key)
      }
      spareCells[cell.tile.id] = cell
    }
  }
  var homePosition: CGFloat = 0, folderPosition: CGFloat = 0
  var previousPage = 0, previousSub = 0
  var lastFocus = -1
  var lastLayout: Layout?
  var lastQuery = ""
  var lastDots = ""
  var lastLanguage = ""
  var lastSize = CGSize.zero
  var dragView: Artwork?
  var edge: Task<Void, Never>?
  var edgeDirection = 0
  var mouseStart: CGPoint?
  var dialog: DialogHost?
  var overview: PageEditor?
  var grid: Metrics {
    let a = b.layout.appearance
    let s = bounds.size
    return Metrics(
      area: CGSize(
        width: min(s.width * 0.86, s.height * 1.36) * a.spacing, height: s.height * 0.70 * a.spacing
      ), folder: false, columns: b.layout.columns, lines: b.layout.rows, scale: a.scale,
      spacing: a.spacing)
  }
  var geometry: FolderGeometry {
    FolderGeometry(side: FolderGeometry.side(forHeight: bounds.height))
  }
  var inner: Metrics { Metrics(area: geometry.grid, folder: true) }
  var blocked: Bool { b.pending != nil || b.customizing != nil || b.settings }
  init(_ board: Board) {
    b = board
    super.init(frame: .zero)
    clipsToBounds = true
    for v in [home, chrome, folders] { addSubview(v) }
    folders.addSubview(maskView)
    maskView.clipsToBounds = true
    folders.addSubview(rename)
    folders.addSubview(subdots)
    rename.alignment = .center
    rename.textColor = .white
    rename.began = { board.editing = true }
    rename.commit = { [weak self] text in
      guard let self, board.editing, let id = self.b.group else { return }
      board.editing = false
      let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
      if !name.isEmpty { board.update { $0.change(id) { $0.name = name } } }
      self.window?.makeFirstResponder(nil)
    }
    chrome.addSubview(bar)
    chrome.addSubview(dots)
    addSubview(done)
    done.run = { board.organize(false) }
    bar.cornerRadius = 20
    dots.cornerRadius = 17
    subdots.cornerRadius = 17
    query.changed = { board.query = $0 }
    observe(board) { [weak self] in self?.invalidate() }
    observe(AppStatus.shared) { [weak self] in self?.invalidate() }
    board.entrance.$spread.dropFirst().sink { [weak self] value in self?.entrance(value) }.store(
      in: &bag)
    board.slide.$x.dropFirst().sink { [weak self] value in self?.pan(value) }.store(in: &bag)
    NotificationCenter.default.publisher(for: .NSCalendarDayChanged).sink { [weak self] _ in
      self?.lastLayout = nil
      self?.invalidate()
    }.store(in: &bag)
  }
  required init?(coder: NSCoder) { fatalError() }
  private var scheduled = false
  func invalidate() {
    guard !scheduled else { return }
    scheduled = true
    DispatchQueue.main.async { [weak self] in
      self?.scheduled = false
      self?.render()
    }
  }
  override func layout() {
    super.layout()
    if bounds.size != lastSize { render() }
  }
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    invalidate()
  }
  func render() {
    guard bounds.width > 0, bounds.height > 0 else { return }
    let refreshArtwork =
      lastLayout != b.layout || lastSize != bounds.size
      || lastLanguage != RocketLanguage.system + tr("Search")
    let changed = refreshArtwork || lastQuery != b.query
    let changeGroup = currentFolder != b.group
    if changed || changeGroup {
      activePlate?.removeFromSuperview()
      activePlate = nil
      if changed {
        if refreshArtwork {
          spareCells.removeAll()
          home.clearViews()
        } else {
          for cells in rootCells.values { recycle(cells) }
        }
        rootCells = [:]
      } else if let id = currentFolder,
        let source = rootCells.values.joined().first(where: { $0.tile.id == id })
      {
        source.art.addSubview(source.art.plate, positioned: .below, relativeTo: source.art.pieces)
        source.art.needsLayout = true
        source.isHidden = false
      }
      maskView.clearViews()
      folderCells = [:]
      lastLayout = b.layout
      lastQuery = b.query
      lastSize = bounds.size
      lastLanguage = RocketLanguage.system + tr("Search")
      lastDots = ""
      pageMotion.stop()
      homePosition = CGFloat(b.page)
      folderPosition = CGFloat(b.sub)
      previousPage = b.page
      previousSub = b.sub
      currentFolder = b.group
      if changeGroup {
        morph.stop()
        expanded = 0
      }
    }
    for v in [home, chrome, folders] where v.frame.size != bounds.size { v.frame = bounds }
    fill(
      .black.withAlphaComponent(
        b.overview
          ? 0.46 : (NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency ? 0.38 : 0.19)))
    home.isHidden = b.overview
    chrome.isHidden = b.overview
    folders.isHidden = b.group == nil
    done.isHidden = !b.organizing || b.overview
    done.title = tr("Done")
    done.frame = CGRect(
      center: CGPoint(x: bounds.width * 0.91, y: bounds.height * 0.085),
      max(86, done.intrinsicContentSize.width + 8), 34)
    if b.overview {
      if overview == nil {
        overview = put(PageEditor(b), bounds)
        overview?.popIn(b.reduce)
      }
      overview?.frame = bounds
      overview?.refresh()
    } else {
      overview?.removeFromSuperview()
      overview = nil
    }
    refreshCells()
    updateControls()
    if let tile = b.folder {
      if activePlate == nil, let source = sourceCell {
        let plate = source.art.plate
        plate.removeFromSuperview()
        folders.addSubview(plate, positioned: .below, relativeTo: maskView)
        activePlate = plate
        source.isHidden = true
        rename.stringValue = tile.name
        if !b.expanded { b.expand(tile.id) }
      }
      if b.editing && rename.currentEditor() == nil {
        window?.makeFirstResponder(rename)
        rename.selectText(nil)
      }
      if !b.editing { rename.stringValue = tile.name }
      if lastExpansion != b.expanded || changeGroup {
        lastExpansion = b.expanded
        let start = expanded
        let end: CGFloat = b.expanded ? 1 : 0
        morph.run(b.reduce ? 0 : 0.39) { [weak self] t in
          self?.expanded = mix(start, end, Motion.ease(t))
          self?.positionFolder()
          self?.applyBlur()
        }
      }
    } else {
      lastExpansion = false
    }
    if previousPage != b.page || previousSub != b.sub || (b.slide.x == 0 && wasPanning) {
      previousPage = b.page
      previousSub = b.sub
      wasPanning = false
      let start = b.group == nil ? homePosition : folderPosition
      let end = CGFloat(b.current)
      pageMotion.run(b.reduce ? 0 : 0.32) { [weak self] t in
        guard let self else { return }
        if self.b.group == nil {
          self.homePosition = mix(start, end, Motion.ease(t))
        } else {
          self.folderPosition = mix(start, end, Motion.ease(t))
        }
        self.position()
        if t == 1 {
          self.refreshCells()
          self.positionRoot(self.b.entrance.spread)
          self.positionFolder()
        }
      }
    }
    positionRoot(b.entrance.spread)
    positionFolder()
    applyBlur()
    if blocked {
      if dialog == nil { dialog = put(DialogHost(b), bounds) }
      dialog?.frame = bounds
      dialog?.refresh()
    } else {
      dialog?.removeFromSuperview()
      dialog = nil
      if lastFocus != b.focus && b.visible && b.group == nil && !b.organizing && !b.overview
        && window != nil
      {
        lastFocus = b.focus
        window?.makeFirstResponder(query)
      }
    }
    if b.drag == nil {
      dragView?.removeFromSuperview()
      dragView = nil
    }
  }
  var lastExpansion = false, wasPanning = false
  var sourceCell: AppCell? { rootCells[b.page]?.first { $0.tile.id == b.group } }
  func refreshCells() {
    for inside in [false, true] {
      if inside && b.group == nil { continue }
      let page = inside ? b.sub : b.page
      let count = inside ? b.count : b.homeCount
      var pages = inside ? folderCells : rootCells
      let target = inside ? maskView : home
      let m = inside ? inner : grid
      let old = inside ? previousSub : previousPage
      var wanted = Set([page, old])
      if inside { wanted.insert(0) }
      if wasPanning || b.slide.x != 0 { wanted.formUnion([page - 1, page + 1]) }
      for p in pages.keys where !wanted.contains(p) {
        if let cells = pages.removeValue(forKey: p) {
          if inside { cells.forEach { $0.removeFromSuperview() } } else { recycle(cells) }
        }
      }
      for p in wanted where p >= 0 && p < count {
        if pages[p] == nil {
          let tiles =
            !inside && b.group != nil
            ? (b.layout.pages.indices.contains(p) ? b.layout.pages[p] : []) : b.tiles(p)
          pages[p] = tiles.map { tile in
            if !inside, let cell = spareCells.removeValue(forKey: tile.id), cell.tile == tile {
              target.addSubview(cell)
              return cell
            }
            let cell = AppCell(tile, b, m.icon)
            cell.activate = { [b] in
              if b.organizing && !tile.folder { b.toggleSelection(tile) } else { b.open(tile) }
            }
            cell.hold = { [b] in b.organize(true) }
            cell.context = { [b] in b.menu(tile) }
            cell.move = { [weak self] point, delta, end in self?.drag(tile, point, delta, end) }
            target.addSubview(cell)
            return cell
          }
        }
        for (i, cell) in (pages[p] ?? []).enumerated() {
          cell.update(
            b, editing: b.organizing && inside == (b.group != nil),
            selected: p == page && b.selected == i && inside == (b.group != nil))
        }
      }
      if inside { folderCells = pages } else { rootCells = pages }
    }
  }
  func entrance(_ spread: CGFloat) {
    guard bounds.width > 0 else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    transformRoot(spread)
    applyBlur(spread)
    CATransaction.commit()
  }
  func applyBlur(_ value: CGFloat? = nil) {
    let s = value ?? b.entrance.spread
    let d = 12 * expanded
    // One filter on the grid avoids allocating a separate filter chain per tile.
    home.blur(max(d, min(11, grid.icon * 0.085) * s))
    chrome.blur(max(d, s * 9))
    if b.group != nil { folders.blur(s * 9) }
  }
  func position() {
    if b.group == nil {
      home.setBoundsOrigin(CGPoint(x: homePosition * bounds.width, y: 0))
    } else if expanded == 1 && b.expanded {
      // A page swipe moves just the viewport, not each icon or the glass.
      maskView.setBoundsOrigin(CGPoint(x: folderPosition * maskView.bounds.width, y: 0))
    } else {
      positionFolder()
    }
  }
  func positionRoot(_ spread: CGFloat) {
    let m = grid
    home.setBoundsOrigin(CGPoint(x: homePosition * bounds.width, y: 0))
    for (p, cells) in rootCells {
      let offset = CGFloat(p) * bounds.width
      for (i, c) in cells.enumerated() {
        let point = m.center(i)
        let x = bounds.midX - m.area.width / 2 + point.x + offset
        let y = bounds.midY - m.area.height / 2 + point.y
        let rect = CGRect(center: CGPoint(x: x, y: y), m.w - 4, min(m.h - 2, m.icon + 30))
        if c.frame != rect { c.frame = rect }
        let size = m.icon * (b.target == c.tile.id ? 1.1 : 1)
        if c.side != size {
          c.side = size
          c.needsLayout = true
        }
      }
    }
    transformRoot(spread)
  }
  // The backing views and tracking areas stay at their resting geometry.
  // Only the composited icon and caption move during a pinch.
  private func transformRoot(_ spread: CGFloat) {
    let m = grid
    let scale = 1 + 0.16 * spread
    for cells in rootCells.values {
      for (i, c) in cells.enumerated() {
        let travel = m.travel(i, spread: spread)
        var transform = CATransform3DMakeScale(scale, scale, 1)
        transform.m41 = c.bounds.midX * (1 - scale) + travel.width
        transform.m42 = c.bounds.midY * (1 - scale) + travel.height
        c.layer?.sublayerTransform = transform
      }
    }
  }
  func positionFolder() {
    guard let source = sourceCell, let plate = activePlate else { return }
    let t = expanded
    let m = inner
    let s = grid.icon
    let v = geometry.viewport
    let start = CGRect(
      center: CGPoint(x: source.frame.midX - home.bounds.minX, y: source.frame.midY - 9), s * 0.82,
      s * 0.82)
    let rect = start.to(CGRect(center: bounds.center, v.width, v.height), t)
    plate.frame = rect
    plate.cornerRadius = mix(s * 0.2, 48, t)
    maskView.frame = rect
    maskView.layer?.cornerRadius = plate.cornerRadius
    let paging = t == 1 && b.expanded
    maskView.setBoundsOrigin(CGPoint(x: paging ? folderPosition * rect.width : 0, y: 0))
    let mid = CGPoint(x: rect.width / 2, y: rect.height / 2)
    for (p, cells) in folderCells {
      let x: CGFloat
      if !b.expanded && b.sub > 0 {
        x = FolderPagePosition(current: b.sub, expanded: false).collapseOffset(
          p, width: rect.width, expansion: t)
      } else {
        x = (CGFloat(p) - (paging ? 0 : folderPosition)) * rect.width
      }
      for (i, c) in cells.enumerated() {
        c.isHidden = !b.expanded && p != 0 && p != b.sub
        let q = m.center(i)
        let dx = mix(CGFloat(i % 3 - 1) * s * 0.234, q.x - m.area.width / 2, t)
        let dy = mix(CGFloat(i / 3 - 1) * s * 0.234 + 9, q.y - m.area.height / 2, t)
        let newSide = mix(s * 0.228, m.icon, t)
        if c.side != newSide {
          c.side = newSide
          c.needsLayout = true
        }
        c.frame = CGRect(
          center: CGPoint(x: mid.x + x + dx, y: mid.y + dy), m.w - 4, min(m.icon + 30, m.h - 2))
        c.caption.alphaValue = t
        c.badge?.alphaValue = t
      }
    }
    rename.frame = CGRect(
      center: CGPoint(x: bounds.midX, y: bounds.midY - v.height / 2 - 34), m.area.width, 38)
    subdots.frame.origin = CGPoint(
      x: bounds.midX - subdots.frame.width / 2, y: bounds.midY + v.height / 2 + 9)
    rename.alphaValue = t
    subdots.alphaValue = t
  }
  func pan(_ x: CGFloat) {
    if x == 0 {
      if wasPanning { invalidate() }
      return
    }
    pageMotion.stop()
    if !wasPanning {
      wasPanning = true
      refreshCells()
      if b.group == nil { positionRoot(b.entrance.spread) } else { positionFolder() }
    }
    if b.group == nil {
      homePosition = CGFloat(b.page) - x / max(1, bounds.width)
    } else {
      folderPosition = CGFloat(b.sub) - x / geometry.viewport.width
    }
    position()
  }
  func updateControls() {
    let key =
      "\(b.page)-\(b.sub)-\(b.count)-\(b.homeCount)-\(b.query.isEmpty)-\(b.marked.count)-\(b.organizing)-\(b.group ?? "")"
    if query.stringValue != b.query { query.stringValue = b.query }
    if key == lastDots { return }
    lastDots = key
    bar.frame = CGRect(center: CGPoint(x: bounds.midX, y: bounds.height * 0.085), 272, 40)
    if b.marked.isEmpty {
      if query.superview == nil {
        let body = Surface(frame: bar.bounds)
        bar.contentView = body
        body.put(
          NSImageView(
            image: NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)!),
          NSRect(x: 15, y: 10, width: 19, height: 20))
        body.put(query, NSRect(x: 42, y: 9, width: 200, height: 22))
        body.symbol("xmark.circle.fill", tr("Cancel"), NSRect(x: 240, y: 5, width: 28, height: 30))
        { [b] in
          b.query = ""
          b.focus += 1
        }
      }
      query.placeholderString = tr("Search")
      query.isEnabled = !b.organizing && b.group == nil
      bar.contentView?.subviews.last?.isHidden = b.query.isEmpty
    } else {
      let body = Surface(frame: bar.bounds)
      bar.contentView = body
      body.label("✓  \(b.marked.count)", NSRect(x: 12, y: 10, width: 64, height: 22), 15)
      body.button(tr("Hide"), NSRect(x: 80, y: 5, width: 120, height: 30)) { [b] in
        b.update { $0.hide(b.marked, catalog: b.library.catalog) }
      }
      body.symbol("xmark.circle.fill", tr("Cancel"), NSRect(x: 226, y: 5, width: 30, height: 30)) {
        [b] in b.marked.removeAll()
      }
    }
    for inside in [false, true] {
      let count = inside ? b.count : b.homeCount
      let view = inside ? subdots : dots
      view.isHidden = inside && count < 2
      let extra = !inside && b.query.isEmpty
      let step = min(20, (bounds.width - 100) / CGFloat(count))
      let w = 20 + step * CGFloat(count) + (extra ? 64 : 0)
      view.frame = CGRect(center: CGPoint(x: bounds.midX, y: bounds.height * 0.895), w, 34)
      let body = Surface(frame: view.bounds)
      view.contentView = body
      for i in 0..<count {
        let btn = body.button("●", CGRect(x: 10 + CGFloat(i) * step, y: 2, width: step, height: 30))
        { [b] in b.go(i) }
        btn.isBordered = false
        btn.font = .systemFont(ofSize: 9)
        btn.alphaValue = (inside ? b.sub : b.page) == i ? 1 : 0.4
        btn.setAccessibilityLabel("\(i+1) / \(count)")
      }
      if extra {
        body.put(NSBox(), CGRect(x: w - 68, y: 10, width: 1, height: 14)).boxType = .separator
        body.symbol(
          "square.grid.2x2", tr("Edit Pages"), CGRect(x: w - 61, y: 2, width: 25, height: 30)
        ) { [b] in b.overview = true }
        body.symbol("gearshape", tr("Settings"), CGRect(x: w - 36, y: 2, width: 26, height: 30)) {
          [b] in b.configure()
        }
      }
    }
    empty?.removeFromSuperview()
    if (!b.query.isEmpty && b.results.isEmpty) || (b.folder != nil && b.items.isEmpty) {
      empty = label(tr("No matching apps"), CGRect(center: bounds.center, 360, 32), 18)
    }
  }
  weak var empty: NSTextField?
  override func hitTest(_ p: NSPoint) -> NSView? {
    guard let hit = super.hitTest(p) else { return nil }
    if blocked || b.overview { return hit }
    if hit === done || hit is AppCell || hit is ActionButton { return hit }
    if b.group != nil {
      if hit === rename || hit.isDescendant(of: subdots) { return hit }
      return self
    }
    if hit.isDescendant(of: bar) || hit.isDescendant(of: dots) { return hit }
    // Empty space in the full-size search overlay passes through to the grid.
    if hit === chrome, let cell = home.hitTest(convert(p, from: superview)), cell !== home {
      return cell
    }
    return self
  }
  override func mouseDown(with event: NSEvent) {
    mouseStart = event.locationInWindow
  }
  override func mouseDragged(with event: NSEvent) {
    guard let start = mouseStart else { return }
    b.slide.pan(
      event.locationInWindow.x - start.x, page: b.current, count: b.count,
      width: b.group == nil ? bounds.width : geometry.viewport.width)
  }
  override func mouseUp(with event: NSEvent) {
    guard let start = mouseStart else { return }
    mouseStart = nil
    let dx = event.locationInWindow.x - start.x
    if abs(dx) > 5 || wasPanning {
      finishSwipe(dx)
    } else if b.group == nil || !maskView.frame.contains(convert(event.locationInWindow, from: nil))
    {
      b.back()
    }
  }
  func finishSwipe(_ x: CGFloat) {
    b.go(
      b.current
        + Slide.pageDelta(
          distance: x, predicted: x, width: b.group == nil ? bounds.width : geometry.viewport.width)
    )
  }
  func drag(_ tile: Tile, _ point: CGPoint, _ delta: CGSize, _ end: Bool) {
    let m = b.group == nil ? grid : inner
    if b.drag == nil
      && (wasPanning || (!b.organizing && abs(delta.width) > abs(delta.height) * 1.5))
    {
      if end {
        finishSwipe(delta.width)
      } else {
        b.slide.pan(
          delta.width, page: b.current, count: b.count,
          width: b.group == nil ? bounds.width : geometry.viewport.width)
      }
      return
    }
    guard b.query.isEmpty, b.folder?.rule == nil else { return }
    let loc = convert(point, from: nil)
    let relative = CGPoint(
      x: loc.x - bounds.midX + m.area.width / 2, y: loc.y - bounds.midY + m.area.height / 2)
    let slot = m.slot(relative)
    var onto: Tile?
    if let i = slot, b.normal, !tile.folder, b.tiles(b.page).indices.contains(i) {
      let center = m.center(i)
      let other = b.tiles(b.page)[i]
      if other.id != tile.id && !b.marked.contains(other.id) && other.rule == nil
        && hypot(center.x - relative.x, center.y - 9 - relative.y) < m.icon * 0.33
      {
        onto = other
      }
    }
    if end {
      edge?.cancel()
      edgeDirection = 0
      b.drag = nil
      b.target = nil
      if let slot {
        b.move(tile, page: b.page, index: slot, onto: onto)
      } else if b.group != nil {
        b.extract(tile)
      }
      return
    }
    if b.drag == nil {
      if !b.marked.contains(tile.id) { b.marked.removeAll() }
      b.drag = tile
      b.pointer.sourcePage = b.current
      let ghost = Artwork(tile, b.library)
      addSubview(ghost)
      dragView = ghost
    }
    dragView?.frame = CGRect(center: loc, m.icon, m.icon)
    if b.target != onto?.id { b.target = onto?.id }
    let direction = relative.x < 0 ? -1 : relative.x > m.area.width ? 1 : 0
    if direction != edgeDirection {
      edge?.cancel()
      edgeDirection = direction
      if direction != 0 {
        edge = Task { @MainActor [weak self] in
          try? await Task.sleep(for: .milliseconds(430))
          guard !Task.isCancelled, let b = self?.b, b.drag == tile else { return }
          b.go(b.current + direction)
        }
      }
    }
  }
}

@MainActor final class PageCard: Surface {
  var drop: ((CGPoint) -> Void)?
  var origin = CGPoint.zero
  var start = CGPoint.zero
  override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
  override func mouseDown(with event: NSEvent) {
    origin = frame.origin
    start = event.locationInWindow
  }
  override func mouseDragged(with event: NSEvent) {
    frame.origin = CGPoint(
      x: origin.x + event.locationInWindow.x - start.x,
      y: origin.y - event.locationInWindow.y + start.y)
  }
  override func mouseUp(with event: NSEvent) {
    let delta = CGPoint(x: frame.minX - origin.x, y: frame.minY - origin.y)
    frame.origin = origin
    if hypot(delta.x, delta.y) < 7 { tap?() } else { drop?(delta) }
  }
}
@MainActor final class PageEditor: Surface {
  let b: Board
  var parked = false
  var last: Layout?
  var size = CGSize.zero
  init(_ board: Board) {
    b = board
    super.init(frame: .zero)
  }
  required init?(coder: NSCoder) { fatalError() }
  func change(_ run: (inout Layout) -> Void) {
    let id = b.tiles(b.page).first?.id
    b.update(run)
    if let id, let p = b.layout.pages.firstIndex(where: { $0.contains(where: { $0.id == id }) }) {
      b.page = p
    }
    b.home = b.page
    if b.layout.parked.isEmpty { parked = false }
    refresh()
  }
  func refresh() {
    guard last != b.layout || size != bounds.size else { return }
    clearViews()
    last = b.layout
    size = bounds.size
    let pages = parked ? b.layout.parked : b.layout.pages
    let center = bounds.midX
    put(
      Segment(
        [tr("Edit Pages"), tr("Hidden Pages") + " (\(b.layout.parked.count))"], parked ? 1 : 0
      ) { [weak self] i in
        self?.parked = i == 1
        self?.last = nil
        self?.refresh()
      }, CGRect(x: center - 204, y: 42, width: 310, height: 36))
    button(tr("Done"), CGRect(x: center + 116, y: 42, width: 96, height: 36)) { [b] in b.back() }
    let cols = max(1, min(4, Int(bounds.width / 325)))
    let w = min(340, bounds.width * 0.86 / CGFloat(cols))
    let h = w * 0.64
    let body = scrollBody(
      CGRect(x: 0, y: 110, width: bounds.width, height: max(20, bounds.height - 142)),
      height: CGFloat((pages.count + cols - 1) / cols) * (h + 62))
    for (i, list) in pages.enumerated() {
      let x = center - CGFloat(cols) * w / 2 + CGFloat(i % cols) * w
      let y = CGFloat(i / cols) * (h + 62)
      let card = body.put(PageCard(), CGRect(x: x + 8, y: y + 4, width: w - 16, height: h))
      card.fill(.white.withAlphaComponent(0.12), 22)
      if !parked && i == b.page {
        card.layer?.borderColor = NSColor.controlAccentColor.cgColor
        card.layer?.borderWidth = 3
      }
      let step = min((w - 36) / CGFloat(b.layout.columns), (h - 22) / CGFloat(b.layout.rows))
      for (j, tile) in list.enumerated() {
        let dx = CGFloat(j % b.layout.columns) - CGFloat(b.layout.columns - 1) / 2
        let dy = CGFloat(j / b.layout.columns) - CGFloat(b.layout.rows - 1) / 2
        card.put(
          Artwork(tile, b.library),
          CGRect(center: CGPoint(x: card.bounds.midX + dx * step, y: h / 2 + dy * step), step, step)
        )
      }
      card.tap = { [weak self] in
        guard let self else { return }
        if self.parked {
          self.change { $0.unpark(i) }
        } else {
          self.b.page = i
          self.b.home = i
          self.b.back()
        }
      }
      card.drop = { [weak self] delta in
        guard let self, !self.parked else { return }
        let to = i + Int((delta.x / w).rounded()) + cols * Int((delta.y / (h + 62)).rounded())
        if pages.indices.contains(to) {
          self.change { l in
            let old = l.pages.remove(at: i)
            l.pages.insert(old, at: to)
          }
        }
      }
      body.label(String(i + 1), CGRect(x: x + w / 2 - 15, y: y + h + 15, width: 30, height: 22))
      body.symbol(
        parked ? "eye" : "eye.slash", tr(parked ? "Restore" : "Hide"),
        CGRect(x: x + w / 2 - 60, y: y + h + 8, width: 34, height: 32)
      ) { [weak self] in
        guard let self else { return }
        self.change { if self.parked { $0.unpark(i) } else { $0.park(i) } }
      }.isEnabled = parked || pages.count > 1
      body.symbol(
        "trash", tr("Delete Page"), CGRect(x: x + w / 2 + 26, y: y + h + 8, width: 34, height: 32)
      ) { [weak self] in
        guard let self, let window = self.window else { return }
        let alert = NSAlert()
        alert.messageText = tr("Delete Page?")
        alert.addButton(withTitle: tr("Cancel"))
        alert.addButton(withTitle: tr("Delete Page")).hasDestructiveAction = true
        alert.beginSheetModal(for: window) { reply in
          if reply == .alertSecondButtonReturn && self.b.layout == self.last {
            self.change { $0.deletePage(i, parked: self.parked) }
          }
        }
      }.isEnabled = parked || pages.count > 1
    }
    if pages.isEmpty {
      body.label(tr("Hidden Pages"), CGRect(center: body.bounds.center, 360, 36), 18)
    }
  }
}
