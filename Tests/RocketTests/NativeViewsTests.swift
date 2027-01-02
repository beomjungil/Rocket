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
  #expect(panel.rows.count == m.apps.count)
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
