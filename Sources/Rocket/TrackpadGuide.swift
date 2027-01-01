import SwiftUI
import ApplicationServices

// All coordinates from Accessibility and the window server use a top-left origin.
enum TrackpadTarget {
  enum Stage { case permission, manual, more, desktop, apps, off }
  struct Match { var stage: Stage; var frame: CGRect? }

  struct Toggle {
    let frame: CGRect
    let enabled: Bool?
  }

  static func next(desktop: Toggle?, apps: Toggle?, more: CGRect?) -> Match {
    if let desktop, desktop.enabled != false {
      return Match(stage: .desktop, frame: desktop.frame)
    }
    if let apps, desktop != nil {
      return Match(stage: apps.enabled == false ? .off : .apps, frame: apps.frame)
    }
    if let more, apps == nil && desktop == nil { return Match(stage: .more, frame: more) }
    return Match(stage: .manual)
  }

  // Without AX permission only anchor the instructions to the Settings
  // window. Never draw a switch outline from estimated coordinates.
  static func manual(_ pid: pid_t) -> Match {
    let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]]
    let frames = windows?.compactMap { info -> CGRect? in
      guard info["kCGWindowOwnerPID"] as? pid_t == pid,
        info["kCGWindowLayer"] as? Int == 0,
        let data = info["kCGWindowBounds"] as? NSDictionary,
        let rect = CGRect(dictionaryRepresentation: data), rect.width > 480, rect.height > 400
      else { return nil }
      return rect
    }
    guard let frame = frames?.max(by: { $0.width * $0.height < $1.width * $1.height })
    else { return Match(stage: .manual) }
    return Match(stage: .manual, frame: CGRect(x: frame.maxX - 66, y: frame.minY + frame.height * 0.7,
                                               width: 36, height: 16))
  }

  static func read(_ pid: pid_t) -> Match {
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.12)
    func value(_ e: AXUIElement, _ key: String) -> CFTypeRef? {
      var object: CFTypeRef?
      guard AXUIElementCopyAttributeValue(e, key as CFString, &object) == .success else { return nil }
      return object
    }
    func frame(_ e: AXUIElement) -> CGRect? {
      guard let p = value(e, "AXPosition"), let s = value(e, "AXSize"),
        CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
      var point = CGPoint.zero, size = CGSize.zero
      guard AXValueGetValue(p as! AXValue, .cgPoint, &point),
        AXValueGetValue(s as! AXValue, .cgSize, &size), size.width > 0, size.height > 0
      else { return nil }
      return CGRect(origin: point, size: size)
    }
    let fallback = Match(stage: .manual)
    guard let win = value(app, "AXFocusedWindow") ?? value(app, "AXMainWindow"),
      CFGetTypeID(win) == AXUIElementGetTypeID() else { return fallback }
    let window = win as! AXUIElement
    guard let bounds = frame(window) else { return fallback }
    var stack = [window], more: CGRect?, appsLabel: CGRect?, desktopLabel: CGRect?
    var apps: Toggle?, desktop: Toggle?, toggles: [Toggle] = []
    for _ in 0..<350 {
      guard let item = stack.popLast() else { break }
      let role = value(item, "AXRole") as? String ?? ""
      if ["AXOutline", "AXToolbar", "AXSearchField"].contains(role) { continue }
      if let children = value(item, "AXChildren") as? [AXUIElement] {
        stack.append(contentsOf: children)
      }
      guard ["AXCheckBox","AXSwitch","AXStaticText","AXRadioButton","AXButton"].contains(role),
        let rect = frame(item), bounds.contains(rect), rect.height < 100 else { continue }
      let rawValue = value(item, "AXValue")
      if role == "AXCheckBox" || role == "AXSwitch" {
        let toggle = Toggle(frame: rect, enabled: (rawValue as? NSNumber)?.boolValue)
        toggles.append(toggle)
        switch value(item, "AXIdentifier") as? String {
        case "ShowDesktopToggle": desktop = toggle
        case "LaunchpadToggle": apps = toggle
        default: break
        }
        if desktop != nil && apps != nil { break }
      }
      let names = [value(item, "AXTitle"), value(item, "AXDescription"), rawValue]
        .compactMap { $0 as? String }
      if RocketLanguage.trackpadLabels["More Gestures"]?.isDisjoint(with: names) == false { more = rect }
      if RocketLanguage.trackpadLabels["Show Desktop"]?.isDisjoint(with: names) == false { desktopLabel = rect }
      if RocketLanguage.trackpadLabels["Apps"]?.isDisjoint(with: names) == false { appsLabel = rect }
    }
    func near(_ label: CGRect?) -> Toggle? {
      guard let label, more != nil else { return nil }
      return toggles.first { abs($0.frame.midY - label.midY) < 20 }
    }
    return next(desktop: desktop ?? near(desktopLabel), apps: apps ?? near(appsLabel), more: more)
  }
}

@MainActor final class TrackpadGuide {
  private var poll: Task<Void, Never>?
  private let hint = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
    backing: .buffered, defer: false)
  private let ring = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
    backing: .buffered, defer: false)
  private var stage: TrackpadTarget.Stage?
  private var icon: RocketIcon = .silverRocket
  private var back: (() -> Void)?

  func start(on screen: NSScreen, guided: Bool, icon: RocketIcon, back: @escaping () -> Void) -> Bool {
    guard let trackpad = URL(string: "x-apple.systempreferences:com.apple.Trackpad-Settings.extension"),
      let privacy = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    else { return false }
    let request = guided && !AXIsProcessTrusted()
    if request {
      let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
      _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }
    guard NSWorkspace.shared.open(request ? privacy : trackpad) else { return false }
    self.icon = icon
    self.back = back
    for p in [ring, hint] {
      p.isOpaque = false
      p.backgroundColor = .clear
      p.hidesOnDeactivate = false
      p.level = .floating
      p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
      p.isReleasedWhenClosed = false
      p.hasShadow = p === hint
    }
    hint.isMovableByWindowBackground = false
    ring.ignoresMouseEvents = true
    ring.contentView = NSHostingView(rootView:
      RoundedRectangle(cornerRadius: 12).strokeBorder(Color.accentColor, lineWidth: 2).padding(5))
    poll = Task { [weak self] in
      var appeared = false
      var waiting = request
      for _ in 0..<600 {
        try? await Task.sleep(for: .milliseconds(400))
        guard !Task.isCancelled, let self else { return }
        if waiting && AXIsProcessTrusted() {
          waiting = false
          self.hint.orderOut(nil)
          guard NSWorkspace.shared.open(trackpad) else { self.back?(); return }
          continue
        }
        guard let app = NSWorkspace.shared.frontmostApplication,
          app.bundleIdentifier == "com.apple.systempreferences" else {
          self.hint.orderOut(nil)
          self.ring.orderOut(nil)
          if appeared && NSRunningApplication.runningApplications(
            withBundleIdentifier: "com.apple.systempreferences").isEmpty { break }
          continue
        }
        appeared = true
        let pid = app.processIdentifier
        let match = await Task.detached(priority: .utility) { [waiting] in
          if waiting {
            return TrackpadTarget.Match(stage: .permission, frame: TrackpadTarget.manual(pid).frame)
          }
          if guided && AXIsProcessTrusted() {
            let match = TrackpadTarget.read(pid)
            if match.frame != nil { return match }
          }
          return TrackpadTarget.manual(pid)
        }.value
        guard !Task.isCancelled else { return }
        guard app.isActive else { continue }
        self.display(match, screen: NSScreen.main ?? screen)
      }
      self?.stop()
    }
    return true
  }

  private func display(_ match: TrackpadTarget.Match, screen: NSScreen) {
    let target = match.frame.map { Self.appKitRect($0, top: NSScreen.screens.first?.frame.maxY ?? 0) }
    let area = (NSScreen.screens.first { s in target.map { s.frame.intersects($0) } ?? false }
      ?? screen).visibleFrame
    if let target, match.stage != .manual && match.stage != .permission {
      ring.setFrame(target.insetBy(dx: -11, dy: -10), display: true)
      if !ring.isVisible { ring.orderFrontRegardless() }
    } else { ring.orderOut(nil) }
    let changed = stage != match.stage
    if changed {
      stage = match.stage
      let view = NSHostingView(rootView: LocalizedRoot(content: TrackpadHint(stage: match.stage, icon: icon) { [weak self] in
        self?.back?()
      }))
      hint.contentView = view
      hint.setContentSize(view.fittingSize)
    }
    let size = hint.frame.size
    let anchor = target ?? CGRect(x: area.maxX - 70, y: area.midY, width: 36, height: 16)
    let origin = Self.hintOrigin(anchor: anchor, size: size, area: area)
    if hint.frame.origin != origin { hint.setFrameOrigin(origin) }
    if !hint.isVisible { hint.orderFrontRegardless() }
  }

  static func hintOrigin(anchor: CGRect, size: CGSize, area: CGRect) -> CGPoint {
    let right = anchor.maxX + 18
    let left = anchor.minX - 18 - size.width
    var x = right + size.width <= area.maxX ? right : left
    var y = anchor.midY - size.height / 2
    if x < area.minX {
      x = anchor.midX - size.width / 2
      y = anchor.minY - size.height - 18
      if y < area.minY { y = anchor.maxY + 18 }
    }
    return CGPoint(x: max(area.minX, min(x, area.maxX - size.width)),
                   y: max(area.minY, min(y, area.maxY - size.height)))
  }

  static func appKitRect(_ rect: CGRect, top: CGFloat) -> CGRect {
    CGRect(x: rect.minX, y: top - rect.maxY, width: rect.width, height: rect.height)
  }

  func stop() {
    poll?.cancel()
    poll = nil
    hint.orderOut(nil)
    ring.orderOut(nil)
    back = nil
  }
}

private struct TrackpadHint: View {
  let stage: TrackpadTarget.Stage
  let icon: RocketIcon
  let back: () -> Void
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        AppDragIcon(icon: icon).frame(width: stage == .permission ? 62 : 32, height: stage == .permission ? 62 : 32)
        Text("Rocket").font(.headline)
        Spacer()
        Button(tr("Return to Rocket", "Rocket으로 돌아가기"), action: back).buttonStyle(.glass)
      }
      switch stage {
      case .permission:
        Text(tr("Press and hold the Rocket icon above, drag it into the Accessibility list, then turn on Rocket."))
      case .more: Text(tr("Select More Gestures.", "‘추가 제스처’를 선택하세요."))
      case .desktop:
        Text(tr("First, turn off Show Desktop so you can turn off Apps.",
                "‘앱’을 끌 수 있도록 먼저 ‘데스크탑 보기’를 꺼주세요."))
      case .apps: Text(tr("Now turn off Apps.", "이제 ‘앱’을 꺼주세요."))
      case .off: Label(tr("Show Desktop and Apps are both off.",
                          "‘데스크탑 보기’와 ‘앱’이 모두 꺼져 있습니다."),
                       systemImage: "checkmark.circle.fill")
      case .manual:
        Text(tr("Trackpad → More Gestures", "트랙패드 → 추가 제스처")).bold()
        Text(tr("1. Turn off Show Desktop.\n2. Turn off Apps.",
                "1. ‘데스크탑 보기’를 먼저 끄세요.\n2. ‘앱’을 끄세요.")).lineSpacing(4)

      }
    }.fixedSize(horizontal: false, vertical: true).frame(width: 350, alignment: .leading)
      .padding(18).background(.regularMaterial, in: .rect(cornerRadius: 24))
  }
}
