import AppKit
import Testing

@testable import Rocket

@Test func launcherModePreference() throws {
  let suite = "Rocket.Mode." + UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  #expect(LauncherMode.current(defaults) == .fullScreen)
  defaults.set("unknown", forKey: LauncherMode.key)
  #expect(LauncherMode.current(defaults) == .fullScreen)
  defaults.set(LauncherMode.compact.rawValue, forKey: LauncherMode.key)
  #expect(LauncherMode.current(try #require(UserDefaults(suiteName: suite))) == .compact)
}

@Test func compactScreenEdges() {
  let screen = CGRect(x: -1024, y: 100, width: 1024, height: 640)
  for edge in [DockEdge.bottom, .left, .right] {
    for point in [CGPoint(x: -1020, y: 120), CGPoint(x: -10, y: 120)] {
      let place = CompactPlacement(screen: screen, visible: screen, edge: edge, point: point)
      #expect(screen.contains(place.frame.insetBy(dx: 16, dy: 16)))
      #expect((0...1).contains(place.anchor.x))
      #expect((0...1).contains(place.anchor.y))
    }
  }
}

@MainActor @Test func compactLibraryFiltering() throws {
  let suite = "Rocket.Library." + UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let b = Board(storage: defaults)
  let tiles = ["Mail", "Books", "Photos", "Notes", "Messages", "Safari"].map {
    Tile("/test/" + $0 + ".app", $0)
  }
  b.library.catalog = Dictionary(uniqueKeysWithValues: tiles.map { ($0.id, $0) })
  b.layout = Layout(pages: [
    [Tile(group: "Work", items: tiles.prefix(2).map(\.id))] + Array(tiles[2...4])
  ])
  b.layout.hidden = [tiles[5].id]
  b.library.launches[tiles[3].id] = 10
  b.library.recent[tiles[2].id] = .now
  let m = CompactModel(b)
  m.prepare()
  #expect(m.groups.first?.1.first == tiles[3].id)
  #expect(m.groups[1].1.first == tiles[2].id)
  #expect(Set(m.groups.flatMap { $0.1 }) == Set(tiles.prefix(5).map(\.id)))
  m.text = "Safari"
  #expect(m.matches.isEmpty)
  m.text = "Mail"
  #expect(m.matches == [tiles[0].id])
  m.back()
  #expect(!m.all)
}

@Test func compactHotCornersFollowVisibleFrame() {
  let screen = CGRect(x: -1024, y: 120, width: 1024, height: 640)
  for edge in [DockEdge.left, .bottom, .right] {
    let visible = CGRect(
      x: -1024 + (edge == .left ? 64 : 0), y: 120 + (edge == .bottom ? 64 : 0),
      width: edge == .bottom ? 1024 : 960, height: edge == .bottom ? 544 : 608)
    for corner in [HotCorner.topLeft, .topRight, .bottomLeft, .bottomRight] {
      let place = CompactPlacement(
        screen: screen, visible: visible, edge: edge, point: nil, corner: corner)
      let panel = place.frame.insetBy(dx: 16, dy: 16)
      let left = corner == .topLeft || corner == .bottomLeft
      let top = corner == .topLeft || corner == .topRight
      #expect(visible.contains(panel))
      #expect((left ? panel.minX - visible.minX : visible.maxX - panel.maxX) == 8)
      #expect((top ? visible.maxY - panel.maxY : panel.minY - visible.minY) == 8)
      #expect(place.anchor.x == (left ? 0 : 1))
      #expect(place.anchor.y == (top ? 0 : 1))
    }
  }
}

@Test func compactDockClickIsConsumedOnce() {
  var click = CompactClick()
  #expect(!click.alreadyHandled(11, now: 5))
  click.mark(11, now: 5)
  #expect(click.alreadyHandled(11, now: 5.3))
  #expect(!click.alreadyHandled(12, now: 5.31))
  click.mark(12, now: 5.31)
  #expect(click.alreadyHandled(12, now: 5.36))
  #expect(!click.alreadyHandled(13, now: 5.37))
  #expect(!click.alreadyHandled(12, now: 7))
}

@MainActor @Test func compactOrderAndSelection() throws {
  let suite = "Rocket.Order." + UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let board = Board(storage: defaults)
  let tiles = ["Alpha", "Beta", "Gamma", "Delta"].map { Tile("/test/" + $0 + ".app", $0) }
  board.library.catalog = Dictionary(uniqueKeysWithValues: tiles.map { ($0.id, $0) })
  board.layout = Layout(pages: [tiles])
  let model = CompactModel(board, storage: defaults)
  model.prepare()
  let first = tiles[0].id
  let second = tiles[1].id
  model.editing = true
  model.reorder(first, group: 0, translation: CGSize(width: 62, height: 0))
  model.back()
  #expect(!model.editing)
  model.prepare()
  #expect(model.groups[0].1.prefix(2).elementsEqual([second, first]))
  #expect(board.layout.pages[0].first?.id == first)
  model.text = "a"
  #expect(model.matches.count == 4)
  model.moveSelection(1)
  #expect(model.selectedID == model.matches[1])
  model.moveSelection(-2)
  #expect(model.selectedID == model.matches.first)
  model.moveSelection(6)
  #expect(model.selectedID == model.matches.last)
  model.text = "xyz"
  model.moveSelection(1)
  #expect(model.selectedID == nil)
  board.removed(tiles[1])
  model.refreshAfterReview()
  #expect(!model.groups[0].1.contains(second))
  #expect(model.text == "xyz")
}

@MainActor @Test func mousePaging() {
  let slide = Slide()
  slide.pan(-210, page: 0, count: 3, width: 900)
  #expect(slide.x == -210)
  slide.pan(100, page: 0, count: 3, width: 900)
  #expect(slide.x == 13)
  #expect(Slide.pageDelta(distance: 30, predicted: 31, width: 900) == 0)
  #expect(Slide.pageDelta(distance: -33, predicted: -250, width: 900) == 1)
  #expect(Slide.pageDelta(distance: 125, predicted: 125, width: 900) == -1)
}
