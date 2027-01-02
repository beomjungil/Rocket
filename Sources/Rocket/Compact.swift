import AppKit
import Combine

private let W: CGFloat = 344
private let H: CGFloat = 586

@MainActor final class CompactModel: ObservableObject {
  static let folderRowHeight: CGFloat = 498 / 4
  let b: Board
  let storage: UserDefaults
  var groupKeys: [String] = []
  @Published var editing = false
  @Published var folder: Int?
  @Published var text = "" { didSet { updateMatches() } }
  @Published var list = false
  @Published var groups: [(String, [String])] = []
  @Published var matches: [String] = []
  @Published private(set) var selectedID: String?

  func moveSelection(_ delta: Int) {
    guard !matches.isEmpty else { return }
    let current = selectedID.flatMap { matches.firstIndex(of: $0) } ?? 0
    selectedID = matches[min(matches.count - 1, max(0, current + delta))]
  }

  func launchSelection() {
    if !editing, all, let selectedID { launch(selectedID) }
  }
  var apps: [String] = []
  var all: Bool { list || !text.isEmpty }
  var lib: Library { b.library }
  init(_ board: Board, storage: UserDefaults = .standard) {
    b = board
    self.storage = storage
  }
  func title(_ id: String) -> String { lib.catalog[id].map(lib.title) ?? "" }
  func launch(_ id: String) {
    guard let tile = lib.catalog[id], !b.layout.hidden.contains(id) else { return }
    b.open(tile)
  }
  func updateMatches() {
    matches = text.isEmpty ? apps : lib.search(text, excluding: b.layout.hidden).map(\.id)
    if !text.isEmpty && editing { matches = ordered(matches, key: "list") }
    selectedID = matches.first
  }
  func prepare(preservingContext: Bool = false) {
    let previousGroup = folder.flatMap { groupKeys.indices.contains($0) ? groupKeys[$0] : nil }
    let selection = selectedID
    let ids = b.layout.all.filter { $0.rule == nil }.flatMap(\.apps).filter {
      lib.catalog[$0] != nil && !b.layout.hidden.contains($0)
    }
    apps = lib.catalog.keys.filter { !b.layout.hidden.contains($0) }.sorted {
      title($0).localizedStandardCompare(title($1)) == .orderedAscending
    }
    apps = ordered(apps, key: "list")
    // Stable sorting keeps the user’s layout order for ties and new installs.
    let ranked = ids.sorted { lib.launches[$0, default: 0] > lib.launches[$1, default: 0] }
    let recent = ids.filter { lib.recent[$0] != nil }.sorted {
      lib.recent[$0, default: .distantPast] > lib.recent[$1, default: .distantPast]
    }
    var buckets = Array(repeating: [String](), count: 4)
    for id in ranked {
      if lib.smartCategories[id] == nil {
        lib.smartCategories[id] =
          Bundle(path: id)?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String
          ?? ""
      }
      let tag = lib.smartCategories[id] ?? ""
      let name = URL(fileURLWithPath: id).deletingPathExtension().lastPathComponent
      let index: Int
      if tag.hasSuffix("social-networking")
        || ["Messages", "FaceTime", "Phone", "Contacts", "Discord", "Slack", "KakaoTalk", "Mail"]
          .contains(name)
      {
        index = 1
      } else if ["graphics-design", "photography", "video"].contains(where: tag.hasSuffix)
        || ["Photos", "Preview", "Freeform", "Figma", "Photo Booth"].contains(name)
      {
        index = 2
      } else if ["games", "entertainment", "music", "sports", "news", "books"].contains(
        where: tag.hasSuffix)
        || ["Music", "Podcasts", "TV", "Books", "Chess", "Games"].contains(name)
      {
        index = 3
      } else {
        index = 0
      }
      buckets[index].append(id)
    }
    var items = [(tr("Suggestions"), Array(ranked.prefix(4)))]
    if !recent.isEmpty {
      items.append((SmartRule.recent.title, Array(recent.prefix(4))))
    } else {
      items.append((tr("Utilities"), Array(ranked.filter { $0.contains("/Utilities/") }.prefix(4))))
    }
    for (i, title) in [tr("Productivity"), tr("Social"), tr("Creativity"), tr("Entertainment")]
      .enumerated()
    {
      items.append((title, buckets[i]))
    }
    let keys = [
      "suggestions", recent.isEmpty ? "utilities" : "recent", "productivity", "social",
      "creativity", "entertainment",
    ]
    let active = zip(keys, items).filter { !$0.1.1.isEmpty }
    groupKeys = active.map { $0.0 }
    groups = active.map { key, item in (item.0, ordered(item.1, key: key)) }
    if preservingContext {
      folder = previousGroup.flatMap { groupKeys.firstIndex(of: $0) }
      updateMatches()
      if let selection, matches.contains(selection) { selectedID = selection }
    } else {
      reset()
    }
  }
  func reset() {
    editing = false
    folder = nil
    list = false
    text = ""
  }
  func back() {
    if editing {
      editing = false
      return
    }
    if all || folder != nil {
      reset()
    } else {
      b.close()
    }
  }
}

struct CompactPlacement {
  let frame: CGRect
  let anchor: CGPoint
  let scale: CGFloat

  init(screen: CGRect, visible: CGRect, edge: DockEdge, point: CGPoint?, corner: HotCorner = .off) {
    let area = visible.insetBy(dx: 8, dy: 8)
    if corner != .off {
      // AppKit measures y from the bottom, the panel scales from the top.
      let left = corner == .topLeft || corner == .bottomLeft
      let top = corner == .topLeft || corner == .topRight
      let factor = min(1, area.width / W, area.height / H)
      scale = factor
      anchor = CGPoint(x: left ? 0 : 1, y: top ? 0 : 1)
      frame = CGRect(
        x: left ? area.minX : area.maxX - W * factor,
        y: top ? area.maxY - H * factor : area.minY,
        width: W * factor, height: H * factor
      ).insetBy(dx: -16, dy: -16)
      return
    }
    let gap: CGFloat = 68
    let bottom =
      edge == .bottom
      ? min(area.maxY - H * 0.5, max(screen.minY + gap, area.minY, (point?.y ?? screen.minY) + 35))
      : area.minY
    let factor = max(0.1, min(1, (area.maxY - bottom) / H, (area.width - 68) / W))
    scale = factor
    let w = W * factor
    let h = H * factor
    let x: CGFloat
    let y: CGFloat
    if edge == .bottom {
      let center = point?.x ?? area.midX
      x = min(area.maxX - w, max(area.minX, center - w / 2))
      y = bottom
      anchor = CGPoint(x: min(1, max(0, (center - x) / w)), y: 1)
    } else {
      let center = point?.y ?? area.midY
      let proposed =
        edge == .left
        ? max(area.minX, screen.minX + gap, (point?.x ?? screen.minX) + 35)
        : min(area.maxX, screen.maxX - gap, (point?.x ?? screen.maxX) - 35) - w
      x = min(area.maxX - w, max(area.minX, proposed))
      y = min(area.maxY - h, max(area.minY, center - h / 2))
      anchor = CGPoint(x: edge == .left ? 0 : 1, y: min(1, max(0, 1 - (center - y) / h)))
    }
    frame = CGRect(x: x, y: y, width: w, height: h).insetBy(dx: -16, dy: -16)
  }
}

extension Controller {
  func presentCompact(on screen: NSScreen) {
    let place = CompactPlacement(
      screen: screen.frame, visible: screen.visibleFrame, edge: dockEdge, point: dockPoint,
      corner: openingCorner)
    if let existing = panel.contentView as? CompactPanel, existing.canReuse(place) {
      panel.setFrame(place.frame, display: false)
      existing.reopen(place)
      return
    }
    let host = CompactPanel(compactModel, place)
    panel.appearance = nil
    panel.setFrame(place.frame, display: false)
    panel.contentView = host
  }

  func reviewChanged() {
    guard compact, b.visible, let screen = panel.screen else { return }
    if b.pending != nil {
      let host = DialogHost(b)

      let area = screen.visibleFrame
      let height = min(area.height, 640)
      panel.appearance = NSAppearance(named: .darkAqua)
      panel.contentView = host
      panel.setFrame(
        CGRect(x: area.midX - 300, y: area.midY - height / 2, width: 600, height: height),
        display: true)
    } else {
      compactModel.refreshAfterReview()
      presentCompact(on: screen)
    }
    panel.makeKeyAndOrderFront(nil)
  }

  func settingsChanged() {
    guard b.visible, let screen = panel.screen ?? NSScreen.main else { return }
    if !b.settings && compact != (LauncherMode.current() == .compact) {
      panel.alphaValue = 0
      b.entrance.spread = 1
      show()
      return
    }
    guard compact else { return }
    if b.settings {
      let host = DialogHost(b)

      let area = screen.visibleFrame
      b.height = area.height
      b.width = area.width
      panel.appearance = NSAppearance(named: .darkAqua)
      panel.contentView = host
      let size = CGSize(width: min(558, area.width), height: min(670, area.height))
      panel.setFrame(
        CGRect(
          x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width,
          height: size.height), display: true)
    } else {
      compactModel.prepare()
      presentCompact(on: screen)
    }
    panel.makeKeyAndOrderFront(nil)
  }
}

@MainActor private final class CompactPage: Surface {
  override func hitTest(_ point: NSPoint) -> NSView? {
    alphaValue == 0 ? nil : super.hitTest(point)
  }
  func show(_ visible: Bool, animated: Bool) {
    let old = layer?.presentation()?.opacity ?? Float(alphaValue)
    alphaValue = visible ? 1 : 0
    guard animated else { return }
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.duration = 0.18
    fade.fromValue = old
    fade.toValue = alphaValue
    fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
    layer?.add(fade, forKey: "listTransition")
  }
}

@MainActor final class CompactPanel: Surface {
  let model: CompactModel
  private(set) var placement: CompactPlacement
  private let language = RocketLanguage.current
  private let created = Date()
  private let styles: [String: TileStyle]
  private let catalog: [String: Tile]
  func canReuse(_ place: CompactPlacement) -> Bool {
    place.frame.size == placement.frame.size && language === RocketLanguage.current
      && Calendar.current.isDateInToday(created) && styles == model.lib.styles
      && catalog == model.lib.catalog
  }
  func reopen(_ place: CompactPlacement) {
    placement = place
    motion.stop()
    if let i = active, groups.indices.contains(i) {
      if let scroll = currentScroll {
        for cell in cells[i] { groups[i].addSubview(cell) }
        scroll.removeFromSuperview()
        currentScroll = nil
      }
      position(i, 0, 0)
    }
    active = nil
    progress = 0
    showingList = nil
    scale(model.b.entrance.spread)
    render()
    focus()
  }
  let panel = NSGlassEffectView()
  let body = Surface()
  let header = Surface()
  private let content = CompactPage()
  let query = AppSearchField(tr("Search"))
  let motion = Motion()
  var groups = [Surface]()
  var labels = [ActionButton]()
  var cells = [[AppCell]]()
  var rows = [AppCell]()
  var active: Int?
  private var groupIDs: [[String]]?
  private var showingList: Bool?
  private let results = CompactPage()
  private lazy var document = results.scrollBody(
    CGRect(x: 20, y: 69, width: 304, height: 495), height: 495)
  private lazy var emptyResults = document.label(
    tr("No matching apps"), CGRect(x: 0, y: 48, width: 304, height: 22))
  private var resultIDs: [String]?
  private var displayedSelection: String?
  private var visibleRange = 0..<0
  private var observingList = false
  weak var listButton: ActionButton?
  var headerKey = ""
  var scheduled = false
  var progress: CGFloat = 0
  var currentScroll: NSScrollView?
  init(_ m: CompactModel, _ placement: CompactPlacement) {
    self.model = m
    styles = m.lib.styles
    catalog = m.lib.catalog
    self.placement = placement
    super.init(frame: CGRect(origin: .zero, size: placement.frame.size))
    addSubview(panel)
    panel.frame = bounds.insetBy(dx: 16, dy: 16)
    panel.bounds = CGRect(x: 0, y: 0, width: W, height: H)
    panel.cornerRadius = 36 * placement.scale
    panel.contentView = body
    body.frame = panel.bounds
    body.put(content, CGRect(x: 0, y: 0, width: W, height: H))
    body.put(results, content.frame)
    body.put(header, CGRect(x: 0, y: 0, width: W, height: 67))
    query.changed = { m.text = $0 }
    observe(m) { [weak self] in self?.invalidate() }
    observe(AppStatus.shared) { [weak self] in self?.invalidate() }
    m.b.entrance.$spread.sink { [weak self] t in self?.scale(t) }.store(in: &bag)
    scale(m.b.entrance.spread)
    render()
  }
  required init?(coder: NSCoder) { fatalError() }
  func scale(_ t: CGFloat) {
    let target = bounds.insetBy(dx: 16, dy: 16)
    let k = 1 - 0.82 * t
    let anchor = placement.anchor
    // Keep AppKit at final backing resolution throughout the Dock animation.
    var transform = CATransform3DMakeScale(k, k, 1)
    transform.m41 = (target.minX + target.width * anchor.x) * (1 - k)
    transform.m42 = (target.minY + target.height * anchor.y) * (1 - k)
    layer?.sublayerTransform = transform
  }
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    DispatchQueue.main.async { [weak self] in self?.focus() }
  }
  func focus() { if model.folder == nil && !model.editing { window?.makeFirstResponder(query) } }
  func invalidate() {
    if scheduled { return }
    scheduled = true
    DispatchQueue.main.async { [weak self] in
      self?.scheduled = false
      self?.render()
    }
  }
  func render() {
    let m = model
    let key = "\(m.folder ?? -1) \(m.editing)"
    if key != headerKey {
      headerKey = key
      header.clearViews()
      let end: CGFloat = m.editing ? 86 : 37
      if m.editing {
        let button = header.button(
          tr("Done"), CGRect(x: W - 18 - end, y: 15, width: end, height: 37)
        ) { m.editing = false }
        button.bezelStyle = .glass
        button.bezelColor = .controlAccentColor
      } else {
        control(289, "gearshape", "Settings") { m.b.configure() }
      }
      if let i = m.folder, m.groups.indices.contains(i) {
        control(18, "chevron.backward", "Back") { m.reset() }
        header.label(
          m.groups[i].0, CGRect(x: 62, y: 22, width: W - 88 - end, height: 24), 16, .semibold)
      } else {
        let width = W - 93 - end
        let search = header.glass(CGRect(x: 18, y: 15, width: width, height: 37), 18.5)
        search.put(
          NSImageView(
            image: NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)!),
          CGRect(x: 11, y: 10, width: 18, height: 17))
        search.put(query, CGRect(x: 34, y: 8, width: width - 62, height: 22))
        let clear = search.symbol(
          "xmark.circle.fill", tr("Cancel"), CGRect(x: width - 28, y: 5, width: 26, height: 27)
        ) { m.text = "" }
        clear.isHidden = m.text.isEmpty
        listButton = control(
          28 + width, m.all ? "chevron.backward" : "list.bullet", m.all ? "Back" : "Apps"
        ) {
          if m.all { m.reset() } else { m.list = true }
        }
        focus()
      }
    }
    let help = tr(m.all ? "Back" : "Apps")
    listButton?.image = NSImage(
      systemSymbolName: m.all ? "chevron.backward" : "list.bullet", accessibilityDescription: help)
    listButton?.toolTip = help
    listButton?.setAccessibilityLabel(help)
    if query.stringValue != m.text { query.stringValue = m.text }
    query.superview?.subviews.last?.isHidden = m.text.isEmpty
    if m.all {
      if resultIDs != m.matches { updateList() }
      if displayedSelection != m.selectedID {
        displayedSelection = m.selectedID
        if let id = m.selectedID, let index = m.matches.firstIndex(of: id) {
          document.scrollToVisible(CGRect(x: 0, y: index * 53, width: 304, height: 52))
        }
      }
      displayVisibleRows()
    } else if groupIDs != m.groups.map({ $0.1 }) {
      groupIDs = m.groups.map { $0.1 }
      motion.stop()
      active = nil
      progress = 0
      currentScroll = nil
      groups = []
      labels = []
      cells = []
      content.clearViews()
      buildGroups()
    }
    if showingList != m.all {
      let animate = showingList != nil && !m.b.reduce
      showingList = m.all
      content.show(!m.all, animated: animate)
      results.show(m.all, animated: animate)
    }
    if !m.all && active != m.folder {
      let index = m.folder ?? active
      active = m.folder
      if let i = index, groups.indices.contains(i) {
        let group = groups[i]
        content.addSubview(group, positioned: .above, relativeTo: nil)
        let scrollY = currentScroll?.contentView.bounds.minY ?? 0
        if let scroll = currentScroll {
          for cell in cells[i] { group.addSubview(cell) }
          scroll.removeFromSuperview()
          currentScroll = nil
        }
        if m.folder != nil && cells[i].count < m.groups[i].1.count {
          for j in cells[i].count..<m.groups[i].1.count {
            let extra = cell(m.groups[i].1[j], i, true)
            group.addSubview(extra)
            cells[i].append(extra)
          }
        }
        let start = progress
        let end: CGFloat = m.folder == nil ? 0 : 1
        motion.run(m.b.reduce ? 0 : 0.36) { [weak self] t in
          guard let self else { return }
          self.progress = mix(start, end, Motion.ease(t))
          self.position(i, self.progress, scrollY * (1 - Motion.ease(t)))
          if t == 1 && end == 1 && self.cells[i].count > 12 {
            let doc = group.scrollBody(
              group.bounds,
              height: CGFloat((self.cells[i].count + 2) / 3) * CompactModel.folderRowHeight)
            for c in self.cells[i] {
              c.alphaValue = 1
              doc.addSubview(c)
            }
            self.currentScroll = doc.enclosingScrollView
          }
        }
      }
    }
    if !m.all {
      for (i, items) in cells.enumerated() {
        for (j, c) in items.enumerated() {
          c.update(
            m.b, editing: m.editing && (i == m.folder || j < 3 || items.count <= 4), selected: false
          )
        }
      }
      return
    }
    updateRowSelection()
  }
  private func updateRowSelection() {
    let m = model
    for row in rows {
      let chosen = row.tile.id == m.selectedID
      row.update(m.b, editing: m.editing, selected: chosen)
      if chosen {
        row.fill(.controlAccentColor.withAlphaComponent(0.22), 12)
      }
    }
  }
  @discardableResult func control(
    _ x: CGFloat, _ name: String, _ help: String, _ run: @escaping () -> Void
  ) -> ActionButton {
    header.glass(CGRect(x: x, y: 15, width: 37, height: 37), 18.5).symbol(
      name, tr(help), CGRect(x: 0, y: 0, width: 37, height: 37), run)
  }
  func cell(_ id: String, _ i: Int?, _ mini: Bool = false) -> AppCell {
    let m = model
    let c = AppCell(m.lib.catalog[id] ?? Tile(id, m.title(id)), m.b, 61)
    c.caption.shadow = nil
    c.caption.textColor = .labelColor
    c.caption.font = .systemFont(ofSize: 12, weight: .medium)
    c.activate = {
      if mini && m.folder == nil { m.folder = i } else if !m.editing { m.launch(id) }
    }
    let tile = c.tile
    c.context = { m.b.menu(tile, compact: m) }
    c.hold = { m.editing = true }
    var origin: CGPoint?
    c.move = { [weak c] _, delta, end in
      guard let c, m.editing else { return }
      let base = origin ?? c.frame.origin
      origin = base
      c.frame.origin = end ? base : CGPoint(x: base.x + delta.width, y: base.y + delta.height)
      if end {
        origin = nil
        m.reorder(id, group: i, translation: delta)
      }
    }
    return c
  }
  // Keep the scroll view and surviving rows mounted while the query changes.
  private func updateList() {
    let ids = model.matches
    resultIDs = ids
    document.frame.size.height = max(495, CGFloat(ids.count) * 53)
    emptyResults.isHidden = !ids.isEmpty
    visibleRange = 0..<0
    displayedSelection = nil
    document.scroll(.zero)
    if !observingList, let clip = document.enclosingScrollView?.contentView {
      observingList = true
      clip.postsBoundsChangedNotifications = true
      NotificationCenter.default.publisher(for: NSView.boundsDidChangeNotification, object: clip)
        .receive(on: DispatchQueue.main).sink { [weak self] _ in
          guard let self, self.model.all, self.displayVisibleRows() else { return }
          self.updateRowSelection()
        }.store(in: &bag)
    }
  }
  // Materialize the viewport and two rows on either side, even for large libraries.
  @discardableResult private func displayVisibleRows() -> Bool {
    guard let ids = resultIDs else { return false }
    let top = document.enclosingScrollView?.contentView.bounds.minY ?? 0
    let first = min(ids.count, max(0, Int(floor(top / 53)) - 2))
    let last = min(ids.count, max(first, Int(ceil((top + 495) / 53)) + 2))
    let range = first..<last
    if visibleRange == range && rows.count == range.count { return false }
    visibleRange = range
    var remaining = Dictionary(uniqueKeysWithValues: rows.map { ($0.tile.id, $0) })
    rows = range.map { i in
      let id = ids[i]
      let row = remaining.removeValue(forKey: id) ?? cell(id, nil)
      if row.superview == nil {
        row.list = true
        row.side = 44
        row.caption.alignment = .natural
        row.caption.font = .systemFont(ofSize: 14, weight: .medium)
        document.addSubview(row)
      }
      row.frame = CGRect(x: 0, y: i * 53, width: 304, height: 52)
      return row
    }
    remaining.values.forEach { $0.removeFromSuperview() }
    return true
  }
  func buildGroups() {
    let m = model
    if m.groups.isEmpty {
      content.label(tr("No matching apps"), CGRect(x: 0, y: 120, width: W, height: 30))
    }
    for (i, item) in m.groups.enumerated() {
      let group = Surface()
      group.clipsToBounds = true
      group.fill(
        .white.withAlphaComponent(
          effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? 0.115 : 0.36), 27)
      group.layer?.borderColor = NSColor.white.withAlphaComponent(0.22).cgColor
      group.layer?.borderWidth = 0.5
      group.tap = { if m.folder == nil { m.folder = i } }
      content.addSubview(group)
      groups.append(group)
      let caption = content.button(
        item.0,
        CGRect(
          center: CGPoint(x: CGFloat(i % 2) * 162 + 91, y: CGFloat(i / 2) * 169 + 221), 144, 23)
      ) { m.folder = i }
      caption.font = .systemFont(ofSize: 12.5, weight: .semibold)
      caption.isBordered = false
      labels.append(caption)
      cells.append(
        item.1.prefix(7).enumerated().map { j, id in
          let c = cell(id, i, item.1.count > 4 && j >= 3)
          group.addSubview(c)
          return c
        })
      position(i, 0, 0)
    }
  }
  func position(_ i: Int, _ t: CGFloat, _ offset: CGFloat) {
    let group = groups[i]
    let items = cells[i]
    let start = CGRect(
      center: CGPoint(x: CGFloat(i % 2) * 162 + 91, y: CGFloat(i / 2) * 169 + 139), 144, 137)
    group.frame = start.to(CGRect(x: 18, y: 70, width: 308, height: 498), t)
    group.layer?.cornerRadius = 27 + 3 * t
    for j in groups.indices {
      labels[j].alphaValue = 1 - t
      if j != i {
        groups[j].alphaValue = 1 - t
        groups[j].blur(12 * t)
      }
    }
    for (j, c) in items.enumerated() {
      // Only four miniatures fit in the fourth slot. Keep the remaining
      // rows out of the preview, including the last frames of a collapse.
      let extra = j >= 7
      let reveal = max(0, min(1, (t - 0.76) / 0.24))
      c.isHidden = extra && reveal == 0
      if c.isHidden { continue }
      let mini = items.count > 4 && j >= 3
      let dx = mini ? CGFloat((j - 3) % 2) * 28 + 16 : CGFloat(j % 2) * 62 - 31
      let dy = mini ? CGFloat((j - 3) / 2) * 28 + 16 : CGFloat(j / 2) * 59 - 29.5
      let side: CGFloat = mini ? 30 : 61
      let finalX = 154 + CGFloat(j % 3 - 1) * 96
      let finalY = CGFloat(j / 3) * CompactModel.folderRowHeight + 53 - offset
      let x = extra ? finalX : mix(72 + dx, finalX, t)
      let y = extra ? finalY * group.bounds.height / 498 : mix(68.5 + dy, finalY, t)
      c.side = extra ? 70 : mix(side, 70, t)
      let fits = y + 48 <= group.bounds.height
      c.alphaValue = extra ? (fits ? reveal : 0) : 1
      c.showLabel = reveal > 0
      c.frame = CGRect(
        center: CGPoint(x: x, y: y + (c.showLabel ? 9 : 0)), mix(side, 94, t), mix(side, 100, t))
      c.caption.alphaValue = reveal
      c.needsLayout = true
    }
  }
}
