import Foundation
import Testing

@testable import Rocket

private func identities(_ apps: [String: Tile]) -> [String: CloudDocument.App] {
  Dictionary(uniqueKeysWithValues: apps.keys.map { ($0, CloudDocument.App($0)) })
}

@Test func cloudRoundTripAcrossMacs() throws {
  let a = Tile("/Users/test/Applications/A.app", "A")
  let b = Tile("/Applications/B.app", "B")
  let c = Tile("/Applications/C.app", "C")
  let d = Tile("/Applications/D.app", "D")
  let first = [a.id: a, b.id: b, c.id: c, d.id: d]
  let folder = Tile(group: "Tools", items: [a.id, b.id])
  var local = Layout(pages: [[folder]])
  local.styles[a.id] = TileStyle(name: "Alpha")
  local.styles[folder.id] = TileStyle(tint: 3)
  local.hidden = [c.id]
  local.parked = [[d]]
  let doc = try CloudDocument(local, catalog: identities(first))
  let data = try JSONEncoder().encode(doc)
  #expect(!String(decoding: data, as: UTF8.self).contains("Users"))
  let a2 = Tile("/Applications/A.app", "A")
  let e = Tile("/Applications/E.app", "E")
  let second = [a2.id: a2, d.id: d, e.id: e]
  var incoming = try doc.imported(second, identities: identities(second))
  #expect(incoming.all.map(\.id) == [a2.id, e.id])
  #expect(incoming.parked == [[d]])
  #expect(incoming.styles[a2.id]?.name == "Alpha")
  incoming.styles[a2.id]?.name = "New Name"
  let next = try CloudDocument(incoming, catalog: identities(second), previous: doc)
  let back = try next.imported(first, identities: identities(first))
  local.styles[a.id]?.name = "New Name"
  #expect(back == local)
  #expect(next.revision != doc.revision)
}

@Test func cloudFilePreservesUnknownData() throws {
  let fm = FileManager.default
  let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try fm.createDirectory(at: folder, withIntermediateDirectories: false)
  defer { try? fm.removeItem(at: folder) }
  let file = folder.appendingPathComponent("Rocket Layout.json")
  let a = Tile("/Applications/A.app", "A")
  var doc = try CloudDocument(Layout(pages: [[a]]), catalog: identities([a.id: a]))
  try CloudFile.transact(file) { old in
    #expect(old == nil)
    return doc
  }
  #expect(try CloudFile.read(file)?.revision == doc.revision)
  doc.version = 77
  let unknown = try JSONEncoder().encode(doc)
  try unknown.write(to: file)
  #expect(throws: (any Error).self) { try CloudFile.transact(file) { _ in nil } }
  #expect(try Data(contentsOf: file) == unknown)
  let link = folder.appendingPathComponent("Link.json")
  try fm.createSymbolicLink(at: link, withDestinationURL: file)
  #expect(throws: (any Error).self) { try CloudFile.read(link) }
}

@Test func cloudConflictDecisions() {
  func decide(_ local: Bool, _ remote: Bool, _ choice: CloudLayout.Choice? = nil) -> CloudDecision {
    CloudDecision.resolve(
      localChanged: local, remoteChanged: remote, identical: false, choice: choice)
  }
  #expect(decide(true, true) == .conflict)
  #expect(decide(true, false) == .push)
  #expect(decide(false, true) == .pull)
  #expect(decide(false, false) == .unchanged)
  #expect(decide(true, true, .remote) == .pull)
  #expect(decide(true, true, .local) == .push)
  #expect(
    CloudDecision.resolve(localChanged: true, remoteChanged: true, identical: true, choice: nil)
      == .pull)
}

@Test func cloudMissingMiddleMemberKeepsItsPosition() throws {
  let tiles = ["A", "B", "C"].map { Tile("/Applications/\($0).app", $0) }
  let full = Dictionary(uniqueKeysWithValues: tiles.map { ($0.id, $0) })
  let limited = full.filter { $0.key != tiles[1].id }
  let folder = Tile(group: "Original", items: tiles.map(\.id))
  let layout = Layout(pages: [[folder]])
  let original = try CloudDocument(layout, catalog: identities(full))
  var fewer = try original.imported(limited, identities: identities(limited))
  fewer.pages[0][0].name = "Updated"
  let updated = try CloudDocument(fewer, catalog: identities(limited), previous: original)
  let back = try updated.imported(full, identities: identities(full))
  #expect(back.all.first?.apps == folder.apps)
  #expect(back.all.first?.name == "Updated")
  var duplicates = full
  duplicates["/Other/A.app"] = Tile("/Other/A.app", "A")
  #expect(throws: (any Error).self) {
    try original.imported(duplicates, identities: identities(duplicates))
  }
}
