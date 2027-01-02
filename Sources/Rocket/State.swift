import AppKit
import Combine

@MainActor final class Board: ObservableObject {
  let library = Library()
  @Published var layout = Layout() {
    didSet {
      if oldValue.pages != layout.pages || oldValue.styles != layout.styles {
        library.configure(layout)
      }
    }
  }
  let cloud: CloudLayout
  @Published var customizing: Tile?
  @Published var page = 0
  @Published var sub = 0
  @Published var expanded = false
  @Published var group: String? {
    didSet {
      if group == nil {
        expanded = false
        sub = 0
      }
    }
  }
  var homeCount: Int {
    group != nil || query.isEmpty
      ? max(1, layout.pages.count) : max(1, (results.count + layout.capacity - 1) / layout.capacity)
  }
  func expand(_ id: String) {
    guard group == id else { return }
    expanded = true
  }
  @Published var query = "" {
    didSet {
      // Losing search focus may commit the same empty text on macOS.
      guard oldValue != query else { return }
      if oldValue.isEmpty && !query.isEmpty { home = page }
      results = query.isEmpty ? [] : library.search(query, excluding: layout.hidden)
      page = query.isEmpty ? home : 0
      selected = query.isEmpty || results.isEmpty ? nil : 0
    }
  }
  @Published var results = [Tile]()
  @Published var selected: Int?
  let slide = Slide()
  var needsScan = false
  @Published var settings = false
  @Published var pending: Tile?
  private var reviewOrigin: (page: Int, sub: Int, folder: String?)?
  private let storage: UserDefaults
  init(storage: UserDefaults = .standard) {
    self.storage = storage
    cloud = CloudLayout(storage: storage)
    let saved = storage.object(forKey: "iconChoice") as? Int
    iconChoice = saved.flatMap(RocketIcon.init(rawValue:)) ?? .silverRocket
    // Raw value 0 belonged to the retired grid icon.
    if saved == 0 { storage.set(RocketIcon.silverRocket.rawValue, forKey: "iconChoice") }
  }
  @Published var pinchEnabled =
    UserDefaults.standard.object(forKey: "pinchEnabled") as? Bool ?? true
  @Published var deviceCount = 0
  @Published private(set) var iconChoice: RocketIcon
  func chooseIcon(_ choice: RocketIcon) {
    iconChoice = choice
    storage.set(choice.rawValue, forKey: "iconChoice")
    applyIcon()
  }
  @Published private(set) var iconSaveFailed = false
  func applyIcon() {
    let image = iconChoice.image
    iconSaveFailed = !iconChoice.persist(image, at: Bundle.main.bundleURL)
    NSApp.applicationIconImage = image
  }
  @Published var marked = Set<String>()
  @Published var organizing = false
  @Published var cleaning = false
  func review(_ t: Tile) {
    guard Cleaner.allowed(t), !cleaning, pending == nil else { return }
    let location =
      query.isEmpty && group == nil
      ? layout.pages.firstIndex { page in page.contains { $0.apps.contains(t.id) } } : nil
    let currentPage = location ?? page
    reviewOrigin = (currentPage, sub, group)
    if query.isEmpty { home = currentPage }
    slide.reset()
    page = currentPage
    pending = t
  }
  func finishReview() {
    guard !cleaning else { return }
    restoreReviewPage()
    pending = nil
    reviewOrigin = nil
    if !organizing && group == nil { focus += 1 }
  }
  private func restoreReviewPage() {
    guard let origin = reviewOrigin else { return }
    page = min(origin.page, max(0, homeCount - 1))
    if query.isEmpty { home = page }
    if group != nil && group == origin.folder { sub = min(origin.sub, count - 1) }
  }
  func removed(_ t: Tile) {
    library.catalog.removeValue(forKey: t.id)
    library.keys.removeValue(forKey: t.id)
    library.icons.removeValue(forKey: t.id)
    library.unseen.remove(t.id)
    library.launches[t.id] = nil
    library.recent[t.id] = nil
    undo = []
    redo = []
    var next = layout
    next.reconcile(library.catalog)
    apply(next)
    restoreReviewPage()
    needsScan = true
  }
  func organize(_ value: Bool) {
    if value {
      guard query.isEmpty, !cleaning else { return }
      home = page
      slide.reset()
      selected = nil
    }
    organizing = value
    if !value {
      editing = false
      marked.removeAll()
      drag = nil
      target = nil
      focus += 1
    }
  }
  func configure() {
    if group == nil && pending == nil && customizing == nil {
      settings.toggle()
      if !settings { focus += 1 }
    }
  }
  @Published var visible = false
  @Published var overview = false
  @Published var editing = false
  @Published var focus = 0
  let entrance = Entrance(1)
  let stationary = Entrance(0)
  @Published var drag: Tile?
  let pointer = DragPointer()
  @Published var target: String?
  var home = 0
  var undo = [Layout](), redo = [Layout]()
  var replayWelcome: () -> Void = {}
  var close: () -> Void = {}
  var width: CGFloat = 1000
  var last = Date.distantPast
  var reduce: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  var folder: Tile? { layout.all.first { $0.id == group } }
  var items: [Tile] {
    folder.map { library.members($0).compactMap { library.catalog[$0] } } ?? results
  }
  var size: Int { group == nil ? layout.capacity : 9 }
  var current: Int { group == nil ? page : sub }
  var normal: Bool { group == nil && query.isEmpty }
  var count: Int { normal ? max(1, layout.pages.count) : max(1, (items.count + size - 1) / size) }
  func tiles(_ p: Int) -> [Tile] {
    if normal { return layout.pages.indices.contains(p) ? layout.pages[p] : [] }
    return Array(items.dropFirst(p * size).prefix(size))
  }
  func reloadApplications(_ apps: [Tile]) {
    let selection = selected.flatMap { index -> String? in
      let cells = tiles(current)
      return cells.indices.contains(index) ? cells[index].id : nil
    }
    let fresh = library.scan(storage: storage, discovered: apps)
    if fresh != layout {
      undo.removeAll()
      redo.removeAll()
    }
    apply(fresh)
    if let selection { selected = tiles(current).firstIndex { $0.id == selection } }
    if selected == nil && !query.isEmpty && !tiles(current).isEmpty { selected = 0 }
    needsScan = false
  }
  func save() {
    storage.set(try? JSONEncoder().encode(layout), forKey: "layout")
    storage.set(Array(library.unseen), forKey: "new")
    storage.set(library.recent, forKey: "recentInstalls")
    storage.set(library.launches, forKey: "launchCounts")
    cloud.changed(self)
  }
  func update(_ body: (inout Layout) -> Void) {
    var next = layout
    body(&next)
    let live = Set(next.placements.map(\.id))
    next.styles = next.styles.filter { !$0.key.hasPrefix("group:") || live.contains($0.key) }
    guard next != layout else { return }
    undo.append(layout)
    if undo.count > 50 { undo.removeFirst() }
    redo.removeAll()
    apply(next)
  }
  func apply(_ value: Layout) {
    do {
      marked.removeAll()
      layout = value
      home = min(home, max(0, layout.pages.count - 1))
      if !query.isEmpty { results = library.search(query, excluding: value.hidden) }
      if folder == nil { group = nil }
      page = min(page, max(0, homeCount - 1))
      sub = min(sub, count - 1)
      selected = nil
    }
    save()
  }
  func history(_ forward: Bool) {
    guard query.isEmpty else { return }
    if forward, let next = redo.popLast() {
      undo.append(layout)
      apply(next)
    } else if !forward, let prev = undo.popLast() {
      redo.append(layout)
      apply(prev)
    }
  }
  func open(_ tile: Tile) {
    if tile.folder {
      selected = nil
      sub = 0
      slide.reset()
      expanded = false
      marked.removeAll()
      group = tile.id
    } else {
      NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: tile.id), configuration: .init())
      { _, error in
        DispatchQueue.main.async {
          if let error {
            NSApp.presentError(error)
          } else {
            self.library.unseen.remove(tile.id)
            self.library.launches[tile.id, default: 0] += 1
            self.library.configure(self.layout)
            self.save()
          }
        }
      }
      close()
    }
  }
  func back() {
    if cleaning { return }
    if customizing != nil {
      customizing = nil
      return
    }
    if pending != nil {
      finishReview()
      return
    }
    if organizing && !settings && !editing {
      organize(false)
      return
    }
    if settings {
      configure()
      return
    }
    if editing {
      editing = false
      return
    }
    if let id = group {
      guard expanded else { return }
      selected = nil
      do {
        slide.reset()
        expanded = false
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + (reduce ? 0.01 : 0.41)) {
        guard self.group == id, !self.expanded else { return }
        self.group = nil
        self.focus += 1
      }
      return
    }
    if overview {
      do {
        group = nil
        overview = false
        slide.reset()
        selected = nil
      }
      focus += 1
    } else if !query.isEmpty {
      query = ""
    } else {
      close()
    }
  }
  func go(_ p: Int) {
    do {
      slide.reset()
      let n = min(max(0, p), count - 1)
      if group == nil { page = n } else { sub = n }
      selected = nil
    }
  }
  func wheel(_ event: NSEvent) {
    guard group == nil || expanded else { return }
    guard !overview, !settings, customizing == nil, pending == nil, drag == nil,
      event.momentumPhase.isEmpty
    else {
      return
    }
    let x = event.scrollingDeltaX
    let y = event.scrollingDeltaY
    if event.phase.isEmpty {
      let d = abs(x) > abs(y) ? x : y
      if d != 0 && Date().timeIntervalSince(last) > 0.19 {
        last = Date()
        go(current + (d < 0 ? 1 : -1))
      }
      return
    }
    let span =
      group == nil
      ? width : FolderGeometry(side: FolderGeometry.side(forHeight: height)).viewport.width
    if event.phase.contains(.began) { slide.reset() }
    if event.phase.contains(.cancelled) {
      go(current)
      return
    }
    if event.phase.contains(.ended) {
      let projected = slide.x + slide.speed * 0.085
      go(current + (abs(projected) > min(86, span * 0.12) ? (projected < 0 ? 1 : -1) : 0))
      return
    }
    slide.track(x, y, event.timestamp, current, count, span)
  }
  var height: CGFloat = 900
  func key(_ e: NSEvent) -> Bool {
    if let input = NSApp.keyWindow?.firstResponder as? NSTextView, input.hasMarkedText(),
      (123...126).contains(e.keyCode) || [36, 76, 53].contains(e.keyCode)
    {
      return false
    }
    if e.keyCode == 53 {
      back()
      return true
    }
    if pending != nil || customizing != nil { return false }
    if e.modifierFlags.contains(.command), e.keyCode == 43 {
      configure()
      return true
    }
    if settings { return false }
    if editing { return false }
    if e.modifierFlags.contains(.command) {
      if e.keyCode == 6 && query.isEmpty {
        history(e.modifierFlags.contains(.shift))
        return true
      }
      if e.keyCode == 35 && normal {
        do { overview.toggle() }
        return true
      }
      return false
    }
    if overview { return false }
    let cells = tiles(current)
    switch e.keyCode {
    case 36, 76:
      if let i = selected ?? (cells.count == 1 ? 0 : nil), cells.indices.contains(i) {
        open(cells[i])
      }
    case 123...126:
      let cols = group == nil ? layout.columns : 3
      let d = [-1, 1, cols, -cols][Int(e.keyCode) - 123]
      if selected == nil && abs(d) == 1 {
        go(current + d)
      } else if !cells.isEmpty {
        let i = (selected ?? -d) + d
        if i >= cells.count && current + 1 < count {
          go(current + 1)
          selected = 0
        } else if i < 0 && current > 0 {
          go(current - 1)
          selected = tiles(current).count - 1
        } else {
          selected = min(cells.count - 1, max(0, i))
        }
      }
    default: return false
    }
    return true
  }
}

@MainActor final class Slide: ObservableObject {
  @Published var x: CGFloat = 0
  var speed: CGFloat = 0
  var time: Double = 0
  var horizontal: Bool?
  func reset() {
    if x != 0 { x = 0 }
    speed = 0
    time = 0
    horizontal = nil
  }
  func pan(_ distance: CGFloat, page: Int, count: Int, width: CGFloat) {
    let edge = (page == 0 && distance > 0) || (page == count - 1 && distance < 0)
    x = max(-width, min(width, distance * (edge ? 0.13 : 1)))
  }
  static func pageDelta(distance: CGFloat, predicted: CGFloat, width: CGFloat) -> Int {
    let projected = distance + (predicted - distance) * 0.4
    guard abs(projected) > min(86, width * 0.12) else { return 0 }
    return projected < 0 ? 1 : -1
  }
  func track(
    _ dx: CGFloat, _ dy: CGFloat, _ now: Double, _ page: Int, _ count: Int, _ width: CGFloat
  ) {
    if horizontal == nil && max(abs(dx), abs(dy)) > 0.4 { horizontal = abs(dx) >= abs(dy) }
    guard let horizontal else { return }
    let d = horizontal ? dx : dy
    let edge = (page == 0 && x + d > 0) || (page == count - 1 && x + d < 0)
    let dt = now - time
    if dt > 0 && dt < 0.09 { speed = speed * 0.65 + 0.35 * d / max(0.004, dt) } else { speed = 0 }
    time = now
    x = max(-width, min(width, x + d * (edge ? 0.13 : 1)))
  }
}
