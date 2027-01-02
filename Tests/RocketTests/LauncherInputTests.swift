import AppKit
import CoreServices
import Testing

@testable import Rocket

@MainActor private func withLauncher(_ test: (Board, UserDefaults) throws -> Void) throws {
  _ = NSApplication.shared
  let name = "RocketInputTests." + UUID().uuidString
  let storage = try #require(UserDefaults(suiteName: name))
  defer { storage.removePersistentDomain(forName: name) }
  try test(Board(storage: storage), storage)
}

@MainActor private func press(
  _ board: Board, _ code: UInt16, _ modifiers: NSEvent.ModifierFlags = []
) throws {
  let event = try #require(
    NSEvent.keyEvent(
      with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0,
      context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code
    ))
  #expect(board.key(event))
}

@MainActor @Test func keyboardPagesSearchAndHistory() throws {
  try withLauncher { b, _ in
    b.reloadApplications(apps)
    try press(b, 124)
    #expect(b.page == 1)
    b.query = "app"
    #expect(b.selected == 0)
    try press(b, 125)
    #expect(b.selected == b.layout.columns)
    try press(b, 126)
    #expect(b.selected == 0)
    try press(b, 53)
    #expect(b.page == 1 && b.query.isEmpty)
    try press(b, 123)
    #expect(b.page == 0)
    try press(b, 35, .command)
    #expect(b.overview)
    try press(b, 53)
    #expect(!b.overview)
    try press(b, 43, .command)
    #expect(b.settings)
    try press(b, 53)
    #expect(!b.settings)
    let before = b.layout
    b.update { $0.pages[0].swapAt(0, 1) }
    let after = b.layout
    #expect(before != after)
    try press(b, 6, .command)
    #expect(b.layout == before)
    try press(b, 6, [.shift, .command])
    #expect(b.layout == after)
  }
}

@MainActor @Test func folderReturnAndKeypadEnter() throws {
  try withLauncher { b, _ in
    b.reloadApplications(apps)
    let folder = Tile(group: "Test", items: Array(apps.prefix(12).map(\.id)))
    b.layout = Layout(pages: [[folder]])
    for key: UInt16 in [36, 76] {
      try press(b, key)
      #expect(b.group == folder.id)
      b.expand(folder.id)
      b.selected = 8
      try press(b, 124)
      #expect(b.sub == 1 && b.selected == 0)
      try press(b, 123)
      #expect(b.sub == 0 && b.selected == 8)
      b.group = nil
      b.selected = nil
    }
  }
}

@MainActor @Test func horizontalWheelObeysModalState() throws {
  try withLauncher { b, _ in
    b.reloadApplications(apps)
    let cg = try #require(
      CGEvent(
        scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
        wheel1: 0, wheel2: -120, wheel3: 0))
    let wheel = try #require(NSEvent(cgEvent: cg))
    b.settings = true
    b.wheel(wheel)
    #expect(b.page == 0)
    b.settings = false
    b.wheel(wheel)
    #expect(b.page == 1)
  }
}

@MainActor @Test func liveChangesKeepSearchSelectionAndLayout() throws {
  try withLauncher { b, storage in
    b.reloadApplications(apps)
    b.update { $0.pages[0].swapAt(0, 1) }
    let first = b.layout.pages[0][0]
    b.page = 1
    b.query = "app"
    b.selected = 2
    let selected = b.results[2]
    let m = CompactModel(b, storage: storage)
    m.prepare()
    m.text = "app"
    m.moveSelection(2)
    let id = m.selectedID
    let new = Tile("/New.app", "App 000")
    b.reloadApplications(apps + [new])
    m.prepare(preservingContext: true)
    #expect(b.layout.pages[0][0] == first)
    #expect(b.results.contains(new) && m.matches.contains(new.id))
    #expect(b.results[try #require(b.selected)] == selected)
    #expect(m.text == "app" && m.selectedID == id)
    b.reloadApplications(apps)
    m.prepare(preservingContext: true)
    #expect(!b.results.contains(new) && !m.matches.contains(new.id))
    #expect(!b.library.unseen.contains(new.id))
    try press(b, 53)
    #expect(b.page == 1)
  }
}

@Test func fiveFingerPinchReversesAndCancels() {
  func contacts(_ radius: Double) -> [CGPoint] {
    (0..<5).map { i in
      let angle = Double(i) * 2 * .pi / 5
      return CGPoint(x: 0.5 + radius * cos(angle), y: 0.5 + radius * sin(angle))
    }
  }
  var pinch = Pinch()
  #expect(pinch.feed(contacts(0.2), at: 0) == nil)
  #expect(pinch.feed(contacts(0.16), at: 0.1) == .began(inward: true))
  guard case .progress(let progress) = pinch.feed(contacts(0.12), at: 0.2) else {
    Issue.record("Expected an interactive pinch")
    return
  }
  #expect(progress > 0.5)
  #expect(pinch.feed(contacts(0.2), at: 0.3) == .progress(0))
  #expect(pinch.feed([], at: 0.4) == .ended(commit: false))
}

@MainActor @Test func nestedApplicationChangesTriggerDiscovery() async throws {
  let fm = FileManager.default
  let root = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(
    UUID().uuidString)
  let watched = root.appendingPathComponent("Applications")
  let nested = watched.appendingPathComponent("Tools")
  let bundle = root.appendingPathComponent("Sample.app")
  let dest = nested.appendingPathComponent("Sample.app")
  let binaries = bundle.appendingPathComponent("Contents/MacOS")
  try fm.createDirectory(at: nested, withIntermediateDirectories: true)
  defer { try? fm.removeItem(at: root) }
  try fm.createDirectory(at: binaries, withIntermediateDirectories: true)
  try Data("fixture".utf8).write(to: binaries.appendingPathComponent("Sample"))
  try fm.setAttributes(
    [.posixPermissions: 0o755], ofItemAtPath: binaries.appendingPathComponent("Sample").path)
  let plist = [
    "CFBundleExecutable": "Sample", "CFBundlePackageType": "APPL",
    "CFBundleIdentifier": "local.rocket.sample",
  ]
  try PropertyListEncoder().encode(plist).write(
    to: bundle.appendingPathComponent("Contents/Info.plist"))
  var snapshots = [[String]]()
  let paths = [watched.path]
  let monitor = ApplicationMonitor(paths: paths, since: FSEventsGetCurrentEventId()) {
    snapshots.append(
      Library.discover(paths: paths).map { URL(fileURLWithPath: $0.id).lastPathComponent })
  }
  defer { withExtendedLifetime(monitor) {} }
  try #require(monitor != nil)
  for adding in [true, false] {
    snapshots.removeAll()
    try fm.moveItem(at: adding ? bundle : dest, to: adding ? dest : bundle)
    let expected = adding ? [dest.lastPathComponent] : []
    for _ in 0..<80 where snapshots.last != expected {
      try await Task.sleep(for: .milliseconds(50))
    }
    try #require(snapshots.last == expected)
  }
}
