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
    let visible = CGRect(x: -1024 + (edge == .left ? 64 : 0), y: 120 + (edge == .bottom ? 64 : 0),
                         width: edge == .bottom ? 1024 : 960, height: edge == .bottom ? 544 : 608)
    for corner in [HotCorner.topLeft, .topRight, .bottomLeft, .bottomRight] {
      let place = CompactPlacement(screen: screen, visible: visible, edge: edge, point: nil, corner: corner)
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
