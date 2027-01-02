import AppKit
import Carbon
import Testing

@testable import Rocket

@Test func launcherShortcutRecording() throws {
  let standard = LauncherShortcut.capture(code: kVK_Space, flags: [.control, .option], text: " ")
  #expect(standard == .standard)
  #expect(LauncherShortcut.capture(code: kVK_ANSI_A, flags: [], text: "a") == nil)
  #expect(LauncherShortcut.capture(code: kVK_ANSI_A, flags: .shift, text: "A") == nil)
  #expect(LauncherShortcut.capture(code: kVK_Escape, flags: .control, text: "X") == nil)
  #expect(LauncherShortcut.capture(code: kVK_F14, flags: [], text: "")?.keycaps == ["F14"])
  let custom = try #require(
    LauncherShortcut.capture(code: kVK_ANSI_L, flags: [.control, .command], text: "l"))
  #expect(custom.keycaps == ["⌃", "⌘", "L"])
  #expect(
    try JSONDecoder().decode(LauncherShortcut.self, from: JSONEncoder().encode(custom)) == custom)
}

@Test func cornerInGlobalScreenCoordinates() {
  let display = CGRect(x: -1300, y: -100, width: 1300, height: 800)
  let points = [
    CGPoint(x: -1300, y: 699), CGPoint(x: -1, y: 699),
    CGPoint(x: -1300, y: -100), CGPoint(x: -1, y: -100),
  ]
  for (corner, point) in zip(HotCorner.allCases.dropFirst(), points) {
    #expect(HotCorner.allCases.filter { $0.contains(point, in: display) } == [corner])
  }
  #expect(HotCorner.topRight.contains(CGPoint(x: 0, y: 700), in: display))
  #expect(!HotCorner.topRight.contains(CGPoint(x: 1, y: 699), in: display))
  #expect(!HotCorner.bottomRight.contains(CGPoint(x: -120, y: -100), in: display))
}

@Test func cornerMustBeExitedBeforeRetrigger() {
  var dwell = CornerDwell()
  let results = [0.0, 0.12, 0.25, 1, 2, 3, 3.4].map { dwell.trigger(inside: $0 != 2, time: $0) }
  #expect(results == [false, false, true, false, false, false, true])
}
