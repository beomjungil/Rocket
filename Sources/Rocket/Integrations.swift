import Carbon
import SwiftUI

struct LauncherShortcut: Codable, Equatable {
  let code: UInt32
  let modifiers: UInt32
  let label: String
  static let standard = LauncherShortcut(
    code: UInt32(kVK_Space), modifiers: UInt32(controlKey | optionKey), label: " ")
  private static let functions = [
    kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
    kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
  ]
  static func capture(code: Int, flags: NSEvent.ModifierFlags, text: String) -> Self? {
    let function = functions.firstIndex(of: code)
    guard function != nil || !flags.intersection([.control, .option, .command]).isEmpty,
      code != kVK_Escape
    else { return nil }
    var mask = 0
    if flags.contains(.control) { mask |= controlKey }
    if flags.contains(.option) { mask |= optionKey }
    if flags.contains(.shift) { mask |= shiftKey }
    if flags.contains(.command) { mask |= cmdKey }
    let special = [
      kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
      kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
    ]
    let label = function.map { "F\($0 + 1)" } ?? special[code] ?? text.uppercased()
    guard label.count == 1 || function != nil,
      label.unicodeScalars.allSatisfy({ $0.properties.generalCategory != .privateUse }),
      label.rangeOfCharacter(from: .controlCharacters.union(.illegalCharacters)) == nil
    else { return nil }
    return Self(code: UInt32(code), modifiers: UInt32(mask), label: label)
  }
  var keycaps: [String] {
    [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
      .compactMap { modifiers & UInt32($0.0) == 0 ? nil : $0.1 }
      + [code == kVK_Space ? tr("Space bar") : label]
  }
}

enum HotCorner: String, CaseIterable {
  case off, topLeft, topRight, bottomLeft, bottomRight

  var title: String {
    switch self {
    case .off: tr("Off", "끔")
    case .topLeft: tr("Top Left", "왼쪽 상단")
    case .topRight: tr("Top Right", "오른쪽 상단")
    case .bottomLeft: tr("Bottom Left", "왼쪽 하단")
    case .bottomRight: tr("Bottom Right", "오른쪽 하단")
    }
  }

  func contains(_ p: CGPoint, in frame: CGRect) -> Bool {
    guard self != .off, p.x >= frame.minX, p.x <= frame.maxX, p.y >= frame.minY, p.y <= frame.maxY
    else { return false }
    let x = self == .topLeft || self == .bottomLeft ? frame.minX : frame.maxX
    let y = self == .topLeft || self == .topRight ? frame.maxY : frame.minY
    return abs(p.x - x) <= 3 && abs(p.y - y) <= 3
  }
}

struct CornerDwell {
  private var entered: TimeInterval?
  private var fired = false
  mutating func trigger(inside: Bool, time: TimeInterval) -> Bool {
    guard inside else {
      self = Self()
      return false
    }
    guard let entered else {
      self.entered = time
      return false
    }
    guard !fired, time - entered >= 0.25 else { return false }
    fired = true
    return true
  }
}

@MainActor final class Integrations: ObservableObject {
  static let shared = Integrations()
  @Published private(set) var shortcut =
    UserDefaults.standard.data(forKey: "launcherShortcut")
    .flatMap { try? JSONDecoder().decode(LauncherShortcut.self, from: $0) } ?? .standard
  var shortcutTitle: String { shortcut.keycaps.joined(separator: " ") }
  @Published var recording = false
  @Published var failed = false
  private var key: EventHotKeyRef?
  var registered: Bool { key != nil }

  @Published var corner =
    HotCorner(rawValue: UserDefaults.standard.string(forKey: "hotCorner") ?? "") ?? .off
  {
    didSet {
      UserDefaults.standard.set(corner.rawValue, forKey: "hotCorner")
      monitorCorner()
    }
  }
  private var timer: Timer?
  private var dwell = CornerDwell()

  func start() {
    var type = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    let status = InstallEventHandler(
      GetApplicationEventTarget(),
      { _, _, _ in
        DispatchQueue.main.async {
          if Integrations.shared.recording {
            Integrations.shared.recording = false
          } else {
            (NSApp.delegate as? Controller)?.toggle()
          }
        }
        return noErr
      }, 1, &type, nil, nil)
    guard status == noErr else {
      failed = true
      return
    }
    register(shortcut)
    monitorCorner()
  }

  func capture(_ event: NSEvent) {
    recording = false
    guard event.keyCode != kVK_Escape else { return }
    guard
      let candidate = LauncherShortcut.capture(
        code: Int(event.keyCode), flags: event.modifierFlags,
        text: event.characters(byApplyingModifiers: []) ?? "")
    else {
      failed = true
      return
    }
    register(candidate)
  }

  // Keep the working shortcut installed if another application owns the new one.
  func register(_ candidate: LauncherShortcut) {
    failed = false
    if candidate == shortcut && registered { return }
    var next: EventHotKeyRef?
    let status = RegisterEventHotKey(
      candidate.code, candidate.modifiers,
      EventHotKeyID(signature: 0x4F52_4254, id: 1), GetApplicationEventTarget(), 0, &next)
    guard status == noErr, let next else {
      failed = true
      return
    }
    if let key { UnregisterEventHotKey(key) }
    key = next
    if shortcut != candidate {
      shortcut = candidate
      UserDefaults.standard.set(try? JSONEncoder().encode(candidate), forKey: "launcherShortcut")
    }
    (NSApp.delegate as? Controller)?.updateMenu()
  }

  private func monitorCorner() {
    timer?.invalidate()
    dwell = CornerDwell()
    guard corner != .off else { return }
    // No input monitoring permission. Poll only when the user has enabled a corner.
    timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
      MainActor.assumeIsolated {
        let p = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { self.corner.contains(p, in: $0.frame) }
        let inside = NSEvent.pressedMouseButtons == 0 && screen != nil
        if self.dwell.trigger(inside: inside, time: ProcessInfo.processInfo.systemUptime), let screen {
          (NSApp.delegate as? Controller)?.enterCorner(self.corner, on: screen)
        }
      }
    }
    timer?.tolerance = 0.025
  }
}

@MainActor final class AppStatus: ObservableObject {
  static let shared = AppStatus()
  @Published var showRunning = UserDefaults.standard.bool(forKey: "runningDots") {
    didSet {
      UserDefaults.standard.set(showRunning, forKey: "runningDots")
      refresh()
    }
  }
  @Published private(set) var running = Set<String>()
  private var timer: Timer?
  private var visible = false
  func display(_ visible: Bool) {
    self.visible = visible
    refresh()
  }
  private func refresh() {
    timer?.invalidate()
    // Preserve the outgoing frame while the panel fades out.
    guard visible else { return }
    guard showRunning else {
      running = []
      return
    }
    poll()
    timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
      MainActor.assumeIsolated { self.poll() }
    }
    timer?.tolerance = 0.4
  }
  private func poll() {
    let paths = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.path })
    if paths != running { running = paths }
  }
}

struct ShortcutSettings: View {
  @ObservedObject private var input = Integrations.shared
  var body: some View {
    LabeledContent(tr("Record Shortcut")) {
      HStack {
        Button(input.recording ? tr("Press a shortcut…", "단축키를 누르세요…") : input.shortcutTitle) {
          input.recording.toggle()
        }.help(tr("Record Shortcut", "단축키 기록"))
        Button(tr("Reset", "재설정")) {
          input.recording = false
          input.register(.standard)
        }.disabled(input.shortcut == .standard && !input.recording && input.registered)
      }
    }.onDisappear { input.recording = false }
      if input.failed {
        Text(tr("Shortcut unavailable", "사용할 수 없는 단축키입니다")).foregroundStyle(.orange)
      }
      Picker(tr("Hot Corner", "핫 코너"), selection: $input.corner) {
        ForEach(HotCorner.allCases, id: \.self) { Text($0.title).tag($0) }
      }
  }
}

struct IndicatorSettings: View {
  @ObservedObject private var status = AppStatus.shared
  var body: some View {
      Toggle(tr("Show running apps", "실행 중인 앱 표시"), isOn: $status.showRunning)
  }
}

struct AppIndicators: View {
  let path: String
  @ObservedObject private var status = AppStatus.shared
  var body: some View {
    GeometryReader { geo in
      if status.running.contains(path) {
        Circle().fill(.white).frame(width: 5, height: 5).shadow(radius: 1)
          .position(x: geo.size.width / 2, y: geo.size.height - 2)
      }
    }.allowsHitTesting(false)
  }
}
