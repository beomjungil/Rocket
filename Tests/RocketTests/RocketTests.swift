import AppKit
import Foundation
import Testing

@testable import Rocket

let apps = (0..<78).map { Tile("/\($0).app", "App \($0)") }
@Test func overflow() throws {
  var l = Layout()
  for t in apps { l.insert(t, page: max(0, l.pages.count - 1)) }
  #expect(l.pages.map(\.count) == [35, 35, 8])
  l.move(apps[74], to: 0, index: 4)
  #expect(l.pages[0][4] == apps[74])
  #expect(Set(l.all.map(\.id)) == Set(apps.map(\.id)))
  #expect(l.all.count == 78)
  let data = try JSONEncoder().encode(l)
  #expect(try JSONDecoder().decode(Layout.self, from: data) == l)
}
@Test func folder() {
  var l = Layout(pages: [Array(apps.prefix(12))])
  l.move(apps[1], to: 0, index: 0, onto: apps[0])
  for t in apps[2..<12] { l.move(t, to: 0, index: 0, onto: l.pages[0][0]) }
  #expect(l.all.count == 1)
  #expect(l.all[0].apps.count == 12)
  l.clean([apps[1].id: apps[1]])
  #expect(l.all == [apps[1]])
}
@Test func search() {
  #expect("ㅊ및".latinKeys == "calc")
  #expect("ㅊㅁㅣㅊ".latinKeys == "calc")
  #expect("Calculator".key.score("clac") == 3)
  #expect("calculator".score("calclator") == 4)
  #expect("calendar".score("calc") > "calculator".score("calc"))
}
@Test func geometry() {
  let m = Metrics(area: CGSize(width: 1200, height: 700), folder: false)
  for i in 0..<35 { #expect(m.slot(m.center(i)) == i) }
  #expect(m.slot(CGPoint(x: -1, y: 50)) == nil)
}
@MainActor @Test func localCatalog() {
  let lib = Library()
  let layout = lib.scan()
  #expect(layout.all.flatMap(\.apps).count == lib.catalog.count)
  #expect(lib.search("ㅊ및").first?.id.hasSuffix("/Calculator.app") == true)
  #expect(lib.search("계산기").first?.id.hasSuffix("/Calculator.app") == true)
  #expect(lib.search("safrai").first?.id.hasSuffix("/Safari.app") == true)
}

@Test func changeGrid() throws {
  var l = Layout(pages: [
    Array(apps.prefix(35)), Array(apps.dropFirst(35).prefix(35)), Array(apps.suffix(8)),
  ])
  l.resize(4, 3)
  #expect(l.pages.map(\.count) == [12, 12, 12, 12, 12, 12, 6])
  l.resize(12, 8)
  #expect(l.all == apps)
  #expect(l.pages.count == 1)
  let legacy = try JSONDecoder().decode(Layout.self, from: Data("{\"pages\":[]}".utf8))
  #expect(legacy.capacity == 35)
}
@Test func gesture() {
  var gesture = Pinch()
  let p = [
    CGPoint(x: 0.1, y: 0.1), CGPoint(x: 0.5, y: 0.1), CGPoint(x: 0.1, y: 0.5),
    CGPoint(x: 0.5, y: 0.5),
  ]
  let q = p.map { CGPoint(x: $0.x * 0.7, y: $0.y * 0.7) }
  #expect(gesture.feed(Array(p.prefix(2))) == nil)
  #expect(gesture.feed(p) == nil)
  #expect(gesture.feed(p.map { CGPoint(x: $0.x + 0.12, y: $0.y) }) == nil)
  #expect(gesture.feed(q) == .began(inward: true))
  guard case .progress(let t) = gesture.feed(q) else {
    Issue.record("No change")
    return
  }
  #expect(t > 0.4 && t < 0.7)
  #expect(gesture.feed(q) == nil)
  #expect(gesture.feed(p) == .progress(0))
  #expect(gesture.feed([]) == .ended(commit: false))
  #expect(gesture.feed(q) == nil)
  #expect(gesture.feed(p) == .began(inward: false))
  _ = gesture.feed(p)
  #expect(gesture.feed([]) == .ended(commit: true))
}
@MainActor @Test func scrollAxis() {
  let s = Slide()
  s.track(-8, 1, 0.1, 0, 5, 1000)
  s.track(-5, 20, 0.11, 0, 5, 1000)
  #expect(s.x == -13)
  s.reset()
  s.track(10, 0, 1, 0, 5, 1000)
  #expect(s.x < 2)
}
@Test func radialMovement() {
  let m = Metrics(area: CGSize(width: 1548, height: 818), folder: false)
  #expect(m.travel(17, spread: 1) == .zero)
  #expect(m.travel(0, spread: 1).width < 0)
  #expect(m.travel(0, spread: 1).height < 0)
  #expect(m.travel(34, spread: 1).width > 0)
  #expect(m.travel(34, spread: 1).height > 0)
  for i in 0..<35 { #expect(m.travel(i, spread: 0) == .zero) }
}

@MainActor @Test func overlaysDroppy() {
  #expect(Controller.overlayLevel.rawValue > 1001)
}
@Test func associatedFiles() async throws {
  let fm = FileManager.default
  let base = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(
    UUID().uuidString)
  let app = base.appendingPathComponent("Sample.app")
  let lib = base.appendingPathComponent("Library")
  let bin = base.appendingPathComponent("TestTrash")
  let id = "local.drawer.sample" + UUID().uuidString
  let cache = lib.appendingPathComponent("Caches/" + id)
  let sibling = lib.appendingPathComponent("Caches/" + id + ".other")
  let name = lib.appendingPathComponent("Application Support/Sample")
  let settings = lib.appendingPathComponent("Preferences/" + id + ".plist")
  let shared = lib.appendingPathComponent("Group Containers/" + id)
  let log = lib.appendingPathComponent("Logs/" + id)
  for u in [
    app.appendingPathComponent("Contents"), cache, sibling, name, shared, bin,
    settings.deletingLastPathComponent(), log.deletingLastPathComponent(),
  ] {
    try fm.createDirectory(at: u, withIntermediateDirectories: true)
  }
  defer { try? fm.removeItem(at: base) }
  try fm.createSymbolicLink(at: log, withDestinationURL: shared)
  try Data("data".utf8).write(to: settings)
  let plist = try PropertyListSerialization.data(
    fromPropertyList: [
      "CFBundleIdentifier": id, "CFBundleName": "Sample", "CFBundlePackageType": "APPL",
    ], format: .xml, options: 0)
  try plist.write(to: app.appendingPathComponent("Contents/Info.plist"))
  let worker = Cleaner(app: app, library: lib)
  let files = worker.scan()
  #expect(Set(files.map(\.id)) == Set([app.path, cache.path, name.path, settings.path]))
  #expect(files.first(where: { $0.id == settings.path })?.bytes == 4)
  #expect(files.first(where: { $0.id == name.path })?.selected == false)
  let selected = files.filter { $0.selected && $0.id != settings.path }
  let errors = await worker.remove(
    selected,
    trash: {
      try fm.moveItem(at: $0, to: bin.appendingPathComponent($0.lastPathComponent))
    })
  #expect(errors.isEmpty)
  #expect(!fm.fileExists(atPath: app.path))
  #expect(!fm.fileExists(atPath: cache.path))
  for u in [sibling, name, shared, log, settings] { #expect(fm.fileExists(atPath: u.path)) }
}
@MainActor @Test func pagesIndependent() {
  let b = Board()
  let f = Tile(group: "F", items: apps.prefix(12).map(\.id))
  b.library.catalog = Dictionary(uniqueKeysWithValues: apps.map { ($0.id, $0) })
  b.layout = Layout(pages: [[apps[30]], [f], [apps[45]]])
  b.page = 1
  b.open(f)
  #expect(b.homeCount == 3 && b.page == 1)
  #expect(b.count == 2 && b.sub == 0)
  b.go(1)
  #expect(b.homeCount == 3 && b.page == 1 && b.sub == 1)
}
@MainActor @Test func editKeepsPageAcrossFocusChanges() {
  let b = Board()
  b.layout = Layout(pages: [[apps[0]], [apps[1]], [apps[2]]])
  b.go(2)
  b.organize(true)
  b.query = ""
  #expect(b.page == 2 && b.organizing)
  b.configure()
  b.configure()
  b.organize(false)
  b.query = ""
  #expect(b.page == 2 && !b.organizing)
  b.query = "test"
  b.query = ""
  #expect(b.page == 2)
}
@Test func compactOnRemoval() {
  var l = Layout(pages: [Array(apps.prefix(25))])
  l.resize(4, 3)
  var catalog = Dictionary(uniqueKeysWithValues: apps.map { ($0.id, $0) })
  catalog.removeValue(forKey: apps[3].id)
  l.reconcile(catalog)
  #expect(l.pages.map(\.count) == [12, 12])
  #expect(l.pages[0].last == apps[12])
  #expect(l.all == apps.prefix(25).filter { $0.id != apps[3].id })
  let folder = Tile(group: "Work", items: [apps[0].id, apps[1].id])
  l = Layout(pages: [[folder], [apps[2]]])
  l.reconcile(catalog)
  #expect(l.pages.count == 2)
  catalog.removeValue(forKey: apps[0].id)
  l.reconcile(catalog)
  #expect(l.pages == [[apps[1], apps[2]]])
}
@Test func returnToFirstPage() {
  for n in 1...10 {
    let start = FolderPagePosition(current: n, expanded: true)
    let end = FolderPagePosition(current: n, expanded: false)
    #expect(start.distance(n) == 0 && start.distance(0) == -1)
    #expect(end.distance(n) == 1 && end.distance(0) == 0)
    #expect(end.visible(0) && end.visible(n))
    for p in 1..<n { #expect(!end.visible(p)) }
  }
}
@MainActor @Test func contextMenuPage() throws {
  let suite = "drawer.tests." + UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let b = Board(storage: defaults)
  let tiles = (0..<37).map { Tile("/Applications/Fixture\($0).app", "Fixture\($0)") }
  b.library.catalog = Dictionary(uniqueKeysWithValues: tiles.map { ($0.id, $0) })
  b.layout = Layout(pages: [tiles])
  b.layout.resize(4, 3)
  b.go(2)
  b.review(tiles[27])
  b.query = ""
  #expect(b.page == 2 && b.pending == tiles[27])
  b.back()
  #expect(b.page == 2 && b.pending == nil)
  b.review(tiles[27])
  b.removed(tiles[27])
  b.finishReview()
  #expect(b.page == 2 && b.tiles(2).last == tiles.last)
  b.review(tiles[36])
  b.removed(tiles[36])
  b.finishReview()
  #expect(b.page == 2 && b.layout.pages.count == 3)
  b.layout = Layout(pages: [Array(tiles.prefix(25))])
  b.layout.resize(4, 3)
  b.review(tiles[24])
  b.removed(tiles[24])
  b.finishReview()
  #expect(b.page == 1 && b.layout.pages.count == 2)
}
@Test func authorizationFallback() async throws {
  let fm = FileManager.default
  let base = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(
    UUID().uuidString)
  try fm.createDirectory(at: base, withIntermediateDirectories: true)
  defer { try? fm.removeItem(at: base) }
  let items = try ["Fixture.app", "Cache", "Prefs"].map { name in
    let url = base.appendingPathComponent(name)
    try Data().write(to: url)
    return RemovalItem(
      url: url, identity: try #require(Cleaner.identity(url)), bytes: 0, selected: true,
      kind: "Test")
  }
  let worker = Cleaner(app: items[0].url, library: base)
  var prompted = [URL]()
  var attempts = [URL]()
  var errors = await worker.remove(
    items, authorize: { url in prompted.append(url) },
    trash: { url in
      attempts.append(url)
      if url == items[0].url { throw CocoaError(.fileWriteNoPermission) }
    })
  #expect(errors.isEmpty && prompted == [items[0].url] && attempts == items.map(\.url))
  attempts = []
  prompted = []
  errors = await worker.remove(
    items,
    authorize: { url in
      prompted.append(url)
      throw CocoaError(.userCancelled)
    },
    trash: { url in
      attempts.append(url)
      if url == items[1].url { throw POSIXError(.EACCES) }
    })
  #expect(
    errors.count == 1 && prompted == [items[1].url] && attempts == Array(items.prefix(2)).map(\.url)
  )
  prompted = []
  errors = await worker.remove(
    items, authorize: { prompted.append($0) },
    trash: { _ in throw CocoaError(.fileWriteVolumeReadOnly) })
  #expect(errors.count == 1 && prompted.isEmpty)
}

@MainActor @Test func iconSelectionCompatibility() throws {
  let suite = "drawer.icon.tests." + UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  #expect(Board(storage: defaults).iconChoice == .silverRocket)
  defaults.set(0, forKey: "iconChoice")
  #expect(Board(storage: defaults).iconChoice == .silverRocket)
  #expect(defaults.integer(forKey: "iconChoice") == 3)
  #expect(RocketIcon.allCases == [.launchpad, .apps, .silverRocket])
  for (value, icon) in [(1, RocketIcon.launchpad), (2, .apps), (3, .silverRocket)] {
    defaults.set(value, forKey: "iconChoice")
    #expect(Board(storage: defaults).iconChoice == icon)
    #expect(defaults.integer(forKey: "iconChoice") == value)
  }
}

@MainActor @Test func finderIconOverride() throws {
  let app = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".app")
  try FileManager.default.createDirectory(at: app, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(at: app) }
  let icon = NSWorkspace.shared.icon(forFile: "/System/Applications/Calculator.app")
  let override = app.appendingPathComponent("Icon\r").path
  #expect(RocketIcon.launchpad.persist(icon, at: app))
  #expect(FileManager.default.fileExists(atPath: override))
  #expect(RocketIcon.silverRocket.persist(icon, at: app))
  #expect(!FileManager.default.fileExists(atPath: override))
}

@Test func dockFocusRetry() {
  var focus = OpeningFocus(initialInput: 7)
  let first = focus.claimRetry(input: 7)
  #expect(first)
  let second = focus.claimRetry(input: 7)
  #expect(!second)
  var switched = OpeningFocus(initialInput: 7)
  let retry = switched.claimRetry(input: 8)
  #expect(!retry)
}

@Test func folderPagesStayOnePlateWidthApartDuringCollapse() {
  var incoming = FolderPageOffset(distance: -1, width: 560)
  var outgoing = FolderPageOffset(distance: 0, width: 560)
  incoming.animatableData = .init(-0.5, 320)
  outgoing.animatableData = .init(0.5, 320)
  #expect(incoming.effectValue(size: .zero).m31 == -160)
  #expect(outgoing.effectValue(size: .zero).m31 == 160)
}
