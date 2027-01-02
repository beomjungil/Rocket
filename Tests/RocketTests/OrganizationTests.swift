import Foundation
import Testing

@testable import Rocket

private let demoTiles = (0..<12).map { Tile("/Applications/\($0).app", "App \($0)") }
private let catalog = Dictionary(uniqueKeysWithValues: demoTiles.map { ($0.id, $0) })

@Test func hiddenLayoutAndRestore() throws {
  let folder = Tile(group: "Keep", items: [demoTiles[0].id, demoTiles[1].id])
  var value = Layout(pages: [[folder, demoTiles[2]]])
  value.hide([demoTiles[0].id], catalog: catalog)
  #expect(value.all == [demoTiles[1], demoTiles[2]])
  let data = try JSONEncoder().encode(value)
  var next = try Layout.restore(data, catalog: catalog)
  #expect(next.hidden == [demoTiles[0].id])
  #expect(next.all.count == demoTiles.count - 1)
  #expect(!next.all.contains(demoTiles[0]))
  next.reveal(demoTiles[0])
  next.reveal(demoTiles[0])
  #expect(next.all.last == demoTiles[0])
  #expect(next.all.count == demoTiles.count)
  let old = try JSONDecoder().decode(Layout.self, from: Data(#"{"pages":[]}"#.utf8))
  #expect(old.hidden.isEmpty)
}

@Test func untrustedLayout() throws {
  let other = Tile("/tmp/Other.app", "Other")
  let input = Layout(pages: [[other, Tile(demoTiles[0].id, "Misleading")]])
  let restored = try Layout.restore(JSONEncoder().encode(input), catalog: catalog)
  #expect(restored.all == demoTiles)
  for v in [
    Layout(pages: [[demoTiles[1], demoTiles[1]]]), Layout(pages: [[Tile(group: "x", items: [])]]),
  ] {
    #expect(throws: CocoaError.self) {
      try Layout.restore(JSONEncoder().encode(v), catalog: catalog)
    }
  }
}

@Test func groupedLayout() {
  let custom = Tile(group: "My folder", items: [demoTiles[0].id, demoTiles[1].id])
  let input = Layout(pages: [[custom, demoTiles[2], demoTiles[3]], [demoTiles[4], demoTiles[5]]])
  let output = input.grouped { $0 == demoTiles[3] ? nil : ($0 == demoTiles[5] ? "Solo" : "Music") }
  #expect(output.all.count == 4)
  #expect(output.all.first == custom)
  #expect(output.all[1].apps == [demoTiles[2].id, demoTiles[4].id])
  #expect(output.pages.last == [demoTiles[5]])
}

@MainActor @Test func selectionAcrossPagesAndHistory() throws {
  let name = UUID().uuidString
  let store = try #require(UserDefaults(suiteName: name))
  defer { store.removePersistentDomain(forName: name) }
  let b = Board(storage: store)
  b.library.catalog = catalog
  b.layout = Layout(pages: [[demoTiles[0], demoTiles[1]], [demoTiles[2], demoTiles[3]]])
  b.organize(true)
  b.toggleSelection(demoTiles[2])
  b.toggleSelection(demoTiles[0])
  b.move(demoTiles[2], page: 1, index: 1, onto: demoTiles[3])
  #expect(b.layout.all.last?.apps == [demoTiles[3].id, demoTiles[0].id, demoTiles[2].id])
  #expect(b.marked.isEmpty)
  b.history(false)
  #expect(b.layout.all == Array(demoTiles.prefix(4)))
  b.library.keys = catalog.mapValues { [$0.name.key] }
  b.organize(false)
  b.query = "app"
  b.update { $0.hide([demoTiles[0].id], catalog: catalog) }
  #expect(!b.results.contains(demoTiles[0]))
  b.query = ""
  b.history(false)
  #expect(b.layout.hidden.isEmpty)
}

@Test func multiMoveOverflow() {
  var input = Layout(pages: [Array(demoTiles.prefix(10)), Array(demoTiles.suffix(2))])
  input.columns = 4
  input.rows = 3
  input.moveBatch(Array(demoTiles.suffix(2)), page: 0, index: 2, onto: nil)
  #expect(input.pages.count == 1)
  #expect(input.all[2...3] == demoTiles.suffix(2))
  input.moveBatch([demoTiles[0], demoTiles[1]], page: 1, index: 0, onto: nil)
  #expect(input.pages.last == Array(demoTiles.prefix(2)))
}

@Test func dockActivationStrip() {
  let size = CGSize(width: 1440, height: 900)
  #expect(DockEdge.left.contains(CGPoint(x: 20, y: 400), in: size))
  #expect(DockEdge.right.contains(CGPoint(x: 1430, y: 100), in: size))
  #expect(DockEdge.bottom.contains(CGPoint(x: 720, y: 26), in: size))
  #expect(!DockEdge.bottom.contains(CGPoint(x: 5, y: 90), in: size))
  #expect(!DockEdge.right.contains(CGPoint(x: 8, y: 400), in: size))
}

@MainActor @Test func rescanPreservesHiddenApps() throws {
  let name = UUID().uuidString
  let store = try #require(UserDefaults(suiteName: name))
  defer { store.removePersistentDomain(forName: name) }
  let lib = Library()
  var layout = lib.scan(storage: store)
  let first = try #require(layout.all.first?.apps.first)
  layout.hide([first], catalog: lib.catalog)
  store.set(try JSONEncoder().encode(layout), forKey: "layout")
  let fresh = Library().scan(storage: store)
  #expect(fresh.hidden.contains(first))
  #expect(!fresh.all.flatMap(\.apps).contains(first))
  let grouped = fresh.grouped(by: Layout.category)
  #expect(grouped.all.count < fresh.all.count)
  #expect(grouped.all.flatMap(\.apps).sorted() == fresh.all.flatMap(\.apps).sorted())
}
