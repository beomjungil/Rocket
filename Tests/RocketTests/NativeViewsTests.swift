import AppKit
import Testing

@testable import Rocket

@MainActor private func fixture() -> (Board, UserDefaults, Surface) {
  _ = NSApplication.shared
  let storage = UserDefaults(suiteName: UUID().uuidString)!
  let b = Board(storage: storage)
  b.entrance.spread = 0
  b.library.catalog = Dictionary(uniqueKeysWithValues: apps.map { ($0.id, $0) })
  b.layout = Layout(pages: [Array(apps.prefix(35)), Array(apps[35..<45])])
  return (b, storage, Surface(frame: NSRect(x: 0, y: 0, width: 1200, height: 820)))
}

@MainActor @Test func gridHitAfterDone() throws {
  let (b, _, root) = fixture()
  b.page = 1
  let view = root.put(LauncherView(b), root.bounds)
  view.render()
  let cell = try #require(view.rootCells[1]?.first)
  let point = cell.convert(CGPoint(x: cell.bounds.midX, y: cell.bounds.midY), to: root)
  #expect(view.hitTest(point) === cell)
  cell.hold()
  view.render()
  #expect(b.organizing)
  let done = view.done
  #expect(view.hitTest(CGPoint(x: done.frame.midX, y: done.frame.midY)) === done)
  done.run()
  view.render()
  #expect(!b.organizing && b.page == 1)
  #expect(view.hitTest(point) === cell)
}

@MainActor @Test func compactBackTarget() throws {
  let (b, storage, root) = fixture()
  let m = CompactModel(b, storage: storage)
  m.prepare()
  let position = CompactPlacement(
    screen: root.bounds, visible: root.bounds, edge: .bottom, point: nil)
  let panel = CompactPanel(m, position)
  root.addSubview(panel)
  m.folder = 0
  panel.render()
  root.layoutSubtreeIfNeeded()
  let point = panel.header.convert(CGPoint(x: 21, y: 33), to: root)
  let button = try #require(panel.hitTest(point) as? ActionButton)
  button.run()
  #expect(m.folder == nil)
  m.list = true
  panel.render()
  m.moveSelection(1)
  panel.render()
  #expect(m.selectedID == m.apps[1])
  #expect(panel.rows.count <= 15)
  #expect(panel.rows.map(\.tile.id) == Array(m.apps.prefix(panel.rows.count)))
  m.moveSelection(m.apps.count)
  panel.render()
  #expect(panel.rows.last?.tile.id == m.selectedID)
  #expect(panel.rows.count <= 15)
}

@MainActor @Test func nativeSearchKeepsEditorAcrossFirstMatch() throws {
  let (b, storage, root) = fixture()
  let full = root.put(LauncherView(b), root.bounds)
  full.render()
  let m = CompactModel(b, storage: storage)
  m.prepare()
  let compact = CompactPanel(
    m, CompactPlacement(screen: root.bounds, visible: root.bounds, edge: .bottom, point: nil))
  let container = try #require(compact.query.superview)
  for field: NSSearchField in [full.query, compact.query] {
    #expect(!field.isAutomaticTextCompletionEnabled)
    #expect(field.maximumRecents == 0)
    field.stringValue = "s"
    field.delegate?.controlTextDidChange?(
      Notification(name: NSControl.textDidChangeNotification, object: field))
  }
  compact.render()
  #expect(m.text == "s" && b.query == "s")
  #expect(compact.query.superview === container)
}

@MainActor @Test func folderReusesGlassOnCollapse() throws {
  let (b, _, root) = fixture()
  let tile = Tile(group: "Folder", items: Array(apps.prefix(19).map(\.id)))
  b.layout = Layout(pages: [[tile]])
  let view = root.put(LauncherView(b), root.bounds)
  view.render()
  let source = try #require(view.rootCells[0]?.first)
  let plate = source.art.plate
  b.open(tile)
  view.render()
  #expect(view.activePlate === plate)
  b.sub = 2
  view.render()
  b.group = nil
  view.render()
  #expect(plate.superview === source.art)
  #expect(!source.isHidden)
  #expect(view.rootCells[0]?.first === source)
}

@MainActor @Test func compactSearchFiltersInPlace() throws {
  let (b, storage, root) = fixture()
  let m = CompactModel(b, storage: storage)
  m.prepare()
  let panel = CompactPanel(
    m, CompactPlacement(screen: root.bounds, visible: root.bounds, edge: .bottom, point: nil))
  root.addSubview(panel)
  root.layoutSubtreeIfNeeded()
  let group = try #require(panel.groups.first)
  let cell = try #require(panel.cells.first?.first)
  let p = cell.convert(cell.bounds.center, to: root)
  #expect(panel.hitTest(p) === cell)
  m.text = "App"
  panel.render()
  let first = try #require(panel.rows.first)
  let scroll = try #require(first.enclosingScrollView)
  m.text = first.tile.name
  panel.render()
  #expect(panel.rows.contains { $0 === first })
  #expect(first.enclosingScrollView === scroll)
  #expect(scroll.superview?.layer?.animation(forKey: "pop") == nil)
  m.text = "zzzzzzz"
  panel.render()
  #expect(panel.rows.isEmpty)
  m.text = "App"
  panel.render()
  #expect(panel.rows.first?.enclosingScrollView === scroll)
  m.reset()
  panel.render()
  #expect(panel.groups.first === group)
}

@MainActor @Test func fullScreenMovementIncludesCaptionAndBlur() throws {
  let (b, _, root) = fixture()
  let view = root.put(LauncherView(b), root.bounds)
  view.render()
  let c = try #require(view.rootCells[0]?.first)
  let origin = c.frame.center
  b.entrance.spread = 0.5
  #expect(c.frame.center == origin)
  let transform = try #require(c.layer?.sublayerTransform)
  let travel = view.grid.travel(0, spread: 0.5)
  #expect(abs(transform.m41 + c.bounds.midX * 0.08 - travel.width) < 0.001)
  #expect(abs(transform.m42 + c.bounds.midY * 0.08 - travel.height) < 0.001)
  #expect(c.layer?.sublayerTransform.m11 == 1.08)
  #expect(c.caption.superview === c)
  #expect(c.contentFilters.isEmpty)
  if !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
    #expect(!view.home.contentFilters.isEmpty)
    #expect(!view.chrome.contentFilters.isEmpty)
  }
  b.entrance.spread = 0
  #expect(c.frame.center == origin)
  #expect(c.contentFilters.isEmpty)
  #expect(view.home.contentFilters.isEmpty)
  #expect(c.layer?.sublayerTransform.m11 == 1)
}

@Test func entranceTimingMatchesOriginalCurves() {
  // A cubic Bezier at parameter 0.5 is (3*(p1+p2)+1)/8.
  for (curve, x, y) in [
    (EntranceCurve.open, 0.275, 0.75875), (.close, 0.58625, 0.29375),
    (.fadeIn, 0.30875, 0.70625), (.fadeOut, 0.56375, 0.33125), (.settle, 0.3425, 0.5),
  ] {
    #expect(abs(curve.progress(CGFloat(x)) - CGFloat(y)) < 0.00001)
    #expect(curve.progress(0) == 0)
    #expect(curve.progress(1) == 1)
  }
}

@MainActor @Test func compactUsesFullResolutionGeometryAndClosesIntoSevenSlots() throws {
  let (b, storage, root) = fixture()
  let m = CompactModel(b, storage: storage)
  m.groups = [("Demo", Array(apps.prefix(18).map(\.id)))]
  let place = CompactPlacement(screen: root.bounds, visible: root.bounds, edge: .bottom, point: nil)
  let view = CompactPanel(m, place)
  root.addSubview(view)
  let frame = view.panel.frame
  for t: CGFloat in [1, 0.75, 0.25, 0] {
    view.scale(t)
    #expect(view.panel.frame == frame)
    #expect(view.panel.bounds.size == frame.size)
  }
  let first = try #require(view.cells[0].first)
  #expect(view.cells[0].count == 7)
  m.folder = 0
  view.render()
  view.motion.stop()
  #expect(view.cells[0].count == 18)
  view.position(0, 1, 0)
  let viewport = view.groups[0].bounds
  #expect(view.cells[0].prefix(12).allSatisfy { viewport.contains($0.frame) })
  #expect(view.cells[0].dropFirst(12).allSatisfy { $0.frame.minY >= viewport.maxY })
  for t: CGFloat in [0.7, 0.25, 0.02, 0] {
    view.position(0, t, 0)
    #expect(view.cells[0].dropFirst(7).allSatisfy { $0.isHidden })
    #expect(view.cells[0].prefix(7).allSatisfy { !$0.showLabel })
  }
  m.reset()
  view.reopen(place)
  #expect(view.cells[0].first === first)
  #expect(view.active == nil)
  #expect(view.canReuse(place))
}

@MainActor @Test func pageAndSearchReuseVisibleCells() throws {
  let (b, _, root) = fixture()
  let view = root.put(LauncherView(b), root.bounds)
  view.render()
  let cell = try #require(view.rootCells[0]?.first)
  b.query = cell.tile.name
  view.render()
  #expect(view.rootCells[0]?.contains { $0 === cell } == true)
  b.query = ""
  view.render()
  b.page = 1
  view.render()
  view.pageMotion.stop()
  view.homePosition = 1
  view.position()
  let second = try #require(view.rootCells[1]?.first)
  let point = second.convert(second.bounds.center, to: root)
  #expect(view.hitTest(point) === second)
  view.refreshCells()
  b.page = 0
  view.render()
  #expect(view.rootCells[0]?.first === cell)
}

@MainActor @Test func folderPagingMovesViewportAndResetsForCollapse() throws {
  let (b, _, root) = fixture()
  let folder = Tile(group: "Apps", items: Array(apps.prefix(20).map(\.id)))
  b.layout = Layout(pages: [[folder]])
  let view = root.put(LauncherView(b), root.bounds)
  view.render()
  b.open(folder)
  view.render()
  view.morph.stop()
  view.expanded = 1
  b.go(2)
  view.render()
  view.pageMotion.stop()
  view.folderPosition = 2
  view.position()
  let cell = try #require(view.folderCells[2]?.first)
  let point = cell.convert(cell.bounds.center, to: root)
  #expect(view.hitTest(point) === cell)
  #expect(view.maskView.bounds.minX == 2 * view.maskView.bounds.width)
  b.expanded = false
  view.expanded = 0.4
  view.positionFolder()
  #expect(view.maskView.bounds.minX == 0)
}
