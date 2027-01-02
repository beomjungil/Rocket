import AppKit
import Testing

@testable import Rocket

private let featureApps = (0..<20).map { Tile("/Applications/Test\($0).app", "Test \($0)") }
private let local = Dictionary(uniqueKeysWithValues: featureApps.map { ($0.id, $0) })

@Test func hidePageAndDeleteWithoutUninstalling() throws {
  var value = Layout(pages: [[featureApps[0]], Array(featureApps.dropFirst())])
  value.park(1)
  value.park(0)
  #expect(value.pages.count == 1 && value.parked.count == 1)
  value.resize(4, 3)
  #expect(value.parked.map(\.count) == [12, 7])
  let data = try JSONEncoder().encode(value)
  value = try Layout.restore(data, catalog: local)
  #expect(value.pages == [[featureApps[0]]])
  value.unpark(0)
  value.deletePage(0, parked: true)
  #expect(value.hidden.count == 7)
  value.deletePage(1, parked: false)
  #expect(value.hidden.count == 19)
  value.deletePage(0, parked: false)
  #expect(value.pages == [[featureApps[0]]])
}

@MainActor @Test func smartRulesDoNotMoveOriginals() throws {
  let lib = Library()
  lib.catalog = local
  var value = Layout(pages: [featureApps])
  let now = Date()
  lib.recent = [featureApps[0].id: now, featureApps[1].id: now.addingTimeInterval(-8 * 86400)]
  lib.launches = [featureApps[1].id: 4, featureApps[2].id: 6]
  lib.smartCategories = [
    featureApps[1].id: "public.app-category.action-games",
    featureApps[2].id: "public.app-category.developer-tools",
  ]
  for rule in SmartRule.allCases { value.setSmart(rule, enabled: true, page: 0) }
  let data = try JSONEncoder().encode(value)
  value = try Layout.restore(data, catalog: local)
  lib.configure(value, now: now)
  #expect(lib.smartItems[.recent] == [featureApps[0].id])
  #expect(lib.smartItems[.frequent] == [featureApps[2].id, featureApps[1].id])
  #expect(lib.smartItems[.development] == [featureApps[2].id])
  #expect(lib.smartItems[.games] == [featureApps[1].id])
  #expect(value.all.flatMap(\.apps) == featureApps.map(\.id))
  value.hide([featureApps[1].id], catalog: local)
  lib.configure(value)
  #expect(lib.smartItems[.games, default: []].isEmpty)
  #expect(lib.smartItems[.frequent] == [featureApps[2].id])
}

@MainActor @Test func customSearchAndReset() throws {
  let lib = Library()
  let app = Tile("/Applications/Calculator.app", "Calculator")
  lib.catalog = [app.id: app]
  lib.keys = [app.id: ["calculator", "계산기"]]
  var value = Layout(pages: [[app]])
  value.styles[app.id] = TileStyle(name: "빠른 계산", aliases: ["산수", "Math"])
  lib.configure(value)
  for query in ["ㄱㅅㄱ", "ㅃㄹㄱㅅ", "산수", "math", "calculator"] {
    #expect(lib.search(query) == [app])
  }
  #expect(lib.search("math", excluding: [app.id]).isEmpty)
  #expect(lib.title(app) == "빠른 계산")
  value.styles = [:]
  lib.configure(value)
  #expect(lib.search("math").isEmpty)
  #expect(lib.title(app) == "Calculator")
}

@Test func appearanceMigrationAndBounds() throws {
  var layout = try JSONDecoder().decode(Layout.self, from: Data(#"{"pages":[]}"#.utf8))
  #expect(layout.appearance == GridAppearance() && layout.parked.isEmpty)
  layout.appearance = GridAppearance(scale: 100, spacing: -40, blur: 45)
  let next = try JSONDecoder().decode(Layout.self, from: JSONEncoder().encode(layout))
  #expect(next.appearance == GridAppearance(scale: 1.25, spacing: 0.78, blur: 1))
  let initial = Metrics(area: CGSize(width: 900, height: 700), folder: false)
  var spaced = Metrics(area: CGSize(width: 810, height: 630), folder: false, spacing: 0.9)
  #expect(abs(spaced.icon - initial.icon) < 0.01)
  spaced.scale = 0.8
  #expect(spaced.icon < initial.icon)
}

@MainActor @Test func customIconAndPageMetadataSurviveSaveAndUndo() throws {
  let name = UUID().uuidString
  let store = try #require(UserDefaults(suiteName: name))
  defer { store.removePersistentDomain(forName: name) }
  let b = Board(storage: store)
  b.library.catalog = local
  let f = Tile(group: "Tools", items: [featureApps[0].id, featureApps[1].id])
  b.layout = Layout(pages: [[f], Array(featureApps.dropFirst(2))])
  let imageURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent(
      "docs/rocket.png")
  let data = try #require(TileStyle.load(imageURL))
  b.update {
    $0.styles[featureApps[0].id] = TileStyle(name: "Personal", aliases: ["Search"], png: data)
    $0.styles[f.id] = TileStyle(tint: 2)
    $0.park(0)
  }
  #expect(b.library.customIcons[featureApps[0].id] != nil)
  let saved = try #require(store.data(forKey: "layout"))
  let restored = try Layout.restore(saved, catalog: local)
  #expect(b.layout == restored)
  b.history(false)
  #expect(b.library.customIcons.isEmpty && b.layout.pages.first == [f])
  b.history(true)
  #expect(b.layout.parked == [[f]])
}

@Test func legacyFolderStyleKeepsTintOnly() throws {
  let previous = Data(#"{"aliases":[],"tint":2,"symbol":"heart.fill"}"#.utf8)
  let style = try JSONDecoder().decode(TileStyle.self, from: previous)
  #expect(style == TileStyle(tint: 2))
  let saved = try JSONEncoder().encode(style)
  #expect(!String(decoding: saved, as: UTF8.self).contains("symbol"))
}
