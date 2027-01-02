import AppKit
import Combine
import IOKit

enum WelcomeStep: Int, CaseIterable {
  case welcome, launch, search, mode, organize, folder, icon, dock, trackpad, practice

  static func steps(trackpad: Bool) -> [Self] {
    allCases.filter { trackpad || $0 != .trackpad }
  }

  static func pending(_ defaults: UserDefaults) -> Bool {
    let key = "welcomeCompleted"
    if defaults.object(forKey: key) == nil {
      // Record this before a background scan can create the first layout.
      defaults.set(defaults.data(forKey: "layout") != nil, forKey: key)
    }
    return !defaults.bool(forKey: key)
  }

  static var hasTrackpad: Bool {
    // MultitouchSupport also enumerates Magic Mouse devices.
    var devices: io_iterator_t = 0
    guard
      IOServiceGetMatchingServices(
        kIOMainPortDefault,
        IOServiceMatching("AppleMultitouchDevice"), &devices) == KERN_SUCCESS
    else { return false }
    defer { IOObjectRelease(devices) }
    while true {
      let device = IOIteratorNext(devices)
      guard device != 0 else { return false }
      defer { IOObjectRelease(device) }
      for key in ["Product", "HIDScrollAccelerationType"] {
        if let value = IORegistryEntryCreateCFProperty(device, key as CFString, nil, 0)?
          .takeRetainedValue() as? String, value.localizedCaseInsensitiveContains("trackpad")
        {
          return true
        }
      }
    }
  }

  var demo: Bool { [.launch, .search, .organize, .folder].contains(self) }

  func title(trackpad: Bool) -> String {
    switch self {
    case .welcome: tr("Welcome to Rocket", "Rocket 시작하기")
    case .launch:
      trackpad ? tr("Open with a pinch", "손가락을 모아 열기") : tr("Open with a shortcut", "단축키로 열기")
    case .search: tr("Type to find an app", "이름으로 앱 찾기")
    case .mode: tr("View Mode")
    case .organize: tr("Move an app", "앱 옮기기")
    case .folder: tr("Create a folder", "폴더 만들기")
    case .icon: tr("Choose your Dock icon", "Dock 아이콘 선택")
    case .dock: tr("Add Rocket to the Dock")
    case .trackpad: tr("Set up the trackpad", "트랙패드 설정")
    case .practice: tr("Give it a try", "직접 열어보세요")
    }
  }
  @MainActor func detail(trackpad: Bool) -> String {
    let input = Integrations.shared
    if input.shortcut != .standard {
      if self == .launch && !trackpad {
        return String(
          format: tr("Press %@ to open or close Rocket.", "%@ 키로 Rocket을 열거나 닫으세요."),
          input.shortcutTitle)
      }
      if self == .practice {
        let shortcut = String(
          format: tr("Press %@ now to open your apps.", "지금 %@ 키를 눌러 앱을 열어보세요."),
          input.shortcutTitle)
        return trackpad ? tr("Open with a pinch", "손가락을 모아 열기") + "\n" + shortcut : shortcut
      }
    }
    return switch self {
    case .welcome:
      tr(
        "All your apps, right where you left them.\nTake a moment to learn the essentials.",
        "자주 쓰는 앱을 원하는 자리에 두고 바로 열어보세요.\nRocket의 기본 동작을 함께 살펴봅니다.")
    case .launch:
      trackpad
        ? tr(
          "Bring your thumb and three fingers together.\nSpread them apart to close Rocket.",
          "엄지와 세 손가락을 모으면 앱이 나타납니다.\n다시 펼치면 Rocket이 닫힙니다.")
        : tr(
          "Press Control, Option, and Space together.\nUse the same shortcut to close Rocket.",
          "Control, Option, 스페이스 바를 함께 누르세요.\n같은 단축키로 Rocket을 닫을 수 있습니다.")
    case .search:
      tr(
        "Start typing as soon as Rocket opens.\nPress Return to open the selected app.",
        "Rocket이 열리면 바로 앱 이름을 입력하세요.\nReturn 키를 누르면 선택된 앱이 열립니다.")
    case .mode:
      tr("You can change this later in Settings.")
    case .organize:
      tr(
        "Press and hold until the icons jiggle.\nDrag an app between two others to move it.",
        "아이콘이 흔들릴 때까지 길게 누르세요.\n다른 앱 사이로 드래그하면 자리가 바뀝니다.")
    case .folder:
      tr(
        "Drag one app onto another and pause.\nRelease to put both apps in a folder.",
        "앱을 다른 앱 위로 끌어 잠시 기다리세요.\n손을 떼면 두 앱이 폴더에 담깁니다.")
    case .icon:
      tr(
        "Choose an icon to see it in the Dock above.\nYou can change it anytime in Settings.",
        "아이콘을 선택하면 위의 Dock에서 확인할 수 있습니다.\n나중에 설정에서 변경할 수 있습니다.")
    case .dock:
      tr("Press and hold the Rocket icon above, then drag it between apps in the Dock and release.")
    case .trackpad:
      tr("Trackpad → More Gestures") + "\n" + tr("1. Turn off Show Desktop.\n2. Turn off Apps.")
    case .practice:
      trackpad
        ? tr(
          "Pinch now to open your own apps.\nYou can also press ⌃ ⌥ Space.",
          "지금 엄지와 세 손가락을 모아 앱을 열어보세요.\n⌃ ⌥ Space로도 열 수 있습니다.")
        : tr("Press ⌃ ⌥ Space now to open your apps.", "지금 ⌃ ⌥ Space를 눌러 앱을 열어보세요.")
    }
  }
}

@MainActor final class TourPractice: ObservableObject {
  @Published var progress = 0.0
  @Published var ready = false
  let gesturesConfigured = PassthroughSubject<Void, Never>()
  private var device: UInt?

  func receive(_ event: Pinch.Event, device id: UInt) -> Bool {
    guard ready else { return false }
    switch event {
    case .began(let inward):
      if inward && device == nil { device = id }
    case .progress(let value):
      if device == id { progress = max(0, min(1, value)) }
    case .ended(let commit):
      guard device == id else { return false }
      device = nil
      if commit { return true }
      progress = 0
    }
    return false
  }

  func reset() {
    device = nil
    ready = false
    progress = 0
  }
}

@MainActor final class WelcomeController {
  private var window: Panel?
  private var activating = false
  private var showingDock = false
  private var guide: TrackpadGuide?
  private var finish: (() -> Void)?
  private let practice = TourPractice()
  func pinch(_ event: Pinch.Event, device: UInt) {
    guard window?.isKeyWindow == true else { return }
    if practice.receive(event, device: device) { complete() }
  }
  func returnFromSettings() -> Bool {
    guard guide != nil, let screen = window?.screen ?? NSScreen.main else { return false }
    resume(screen)
    return true
  }

  func shortcut() -> Bool {
    if returnFromSettings() { return true }
    guard practice.ready, window?.isKeyWindow == true else { return false }
    complete()
    return true
  }

  var active: Bool { window != nil }

  func present(board: Board, finish: @escaping () -> Void) {
    guard
      let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
        ?? NSScreen.main
    else { return }
    if window == nil {
      let panel = Panel(
        contentRect: screen.frame, styleMask: [.borderless],
        backing: .buffered, defer: false)
      panel.isReleasedWhenClosed = false
      panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
      panel.hidesOnDeactivate = true
      panel.animationBehavior = .none
      panel.level = Controller.overlayLevel
      panel.isOpaque = false
      panel.hasShadow = false
      panel.alphaValue = 0
      panel.backgroundColor = .clear
      panel.appearance = NSAppearance(named: .darkAqua)
      let material = NSVisualEffectView(frame: panel.contentLayoutRect)
      material.blendingMode = .behindWindow
      material.material = .fullScreenUI
      material.state = .active
      material.autoresizingMask = [.width, .height]
      let host = WelcomeView(
        board: board,
        tourSteps: WelcomeStep.steps(
          trackpad: board.deviceCount > 0 && board.pinchEnabled && WelcomeStep.hasTrackpad),
        practice: practice,
        dockVisibility: { [weak self] visible in
          self?.showingDock = visible
          self?.updatePresentation()
        },
        settings: { [weak self] guided in
          self?.openSettings(guided: guided, icon: board.iconChoice) ?? false
        },
        done: { [weak self] in self?.complete() })

      host.frame = material.bounds
      host.autoresizingMask = [.width, .height]
      material.addSubview(host)
      panel.contentView = material
      self.finish = finish
      window = panel
    }
    resume(screen)
  }

  func resize() {
    if let screen = window?.screen ?? NSScreen.main {
      window?.setFrame(screen.frame, display: true)
    }
  }

  private func updatePresentation() {
    // The real Dock must sit above the drag source and receive drops at any screen edge.
    NSApp.presentationOptions = showingDock ? [] : [.hideMenuBar, .hideDock]
    window?.level = showingDock ? .floating : Controller.overlayLevel
  }

  private func resume(_ screen: NSScreen) {
    let configured = guide?.completed == true
    guide?.stop()
    guide = nil
    if configured { practice.gesturesConfigured.send() }
    window?.setFrame(screen.frame, display: true)
    updatePresentation()
    if NSApp.isHidden { NSApp.unhide(nil) }
    NSApp.activate()
    let entering = window?.isVisible == false
    window?.makeKeyAndOrderFront(nil)
    if entering, let window {
      window.displayIfNeeded()
      NSAnimationContext.runAnimationGroup { context in
        context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.14 : 0.56
        context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        window.animator().alphaValue = 1
      }
    }
    if !NSApp.isActive && !activating {
      activating = true
      let config = NSWorkspace.OpenConfiguration()
      config.addsToRecentItems = false
      NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) {
        [weak self] _, _ in
        DispatchQueue.main.async { self?.activating = false }
      }
    }
  }

  private func openSettings(guided: Bool, icon: RocketIcon) -> Bool {
    guard let screen = window?.screen ?? NSScreen.main else { return false }
    let helper = TrackpadGuide()
    window?.orderOut(nil)
    window?.alphaValue = 0
    NSApp.presentationOptions = []
    guide = helper
    if helper.start(
      on: screen, guided: guided, icon: icon,
      back: { [weak self] in self?.resume(NSScreen.main ?? screen) })
    {
      return true
    }
    resume(screen)
    return false
  }

  private func complete() {
    guard let window else { return }
    guide?.stop()
    guide = nil
    UserDefaults.standard.set(true, forKey: "welcomeCompleted")
    practice.reset()
    showingDock = false
    self.window = nil
    let action = finish
    finish = nil
    action?()
    NSAnimationContext.runAnimationGroup { context in
      context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.32
      window.animator().alphaValue = 0
    } completionHandler: {
      window.orderOut(nil)
    }
  }
}

@MainActor final class WelcomeView: Surface {
  let board: Board
  let tourSteps: [WelcomeStep]
  let practice: TourPractice
  let dockVisibility: (Bool) -> Void
  let settings: (Bool) -> Bool
  let done: () -> Void
  var index = 0
  var size = CGSize.zero
  var steps: [WelcomeStep] {
    tourSteps.filter { LauncherMode.current() == .fullScreen || ($0 != .organize && $0 != .folder) }
  }
  var step: WelcomeStep { steps[index] }
  let demonstration = Motion()
  let content = Surface()
  init(
    board: Board, tourSteps: [WelcomeStep], practice: TourPractice,
    dockVisibility: @escaping (Bool) -> Void, settings: @escaping (Bool) -> Bool,
    done: @escaping () -> Void
  ) {
    self.board = board
    self.tourSteps = tourSteps
    self.practice = practice
    self.dockVisibility = dockVisibility
    self.settings = settings
    self.done = done
    super.init(frame: .zero)
    fill(.black.withAlphaComponent(0.22))
    addSubview(content)
    practice.gesturesConfigured.sink { [weak self] in
      if self?.step == .trackpad { self?.advance(1) }
    }.store(in: &bag)
    NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification).sink {
      [weak self] _ in
      if self?.step == .trackpad { self?.refresh() }
    }.store(in: &bag)
  }
  required init?(coder: NSCoder) { fatalError() }
  override func layout() {
    super.layout()
    if bounds.size != size {
      size = bounds.size
      refresh()
    }
  }
  func advance(_ change: Int) {
    guard steps.indices.contains(index + change) else { return }
    index += change
    dockVisibility(step == .dock)
    practice.reset()
    practice.ready = step == .practice
    refresh()
  }
  func refresh() {
    demonstration.stop()
    content.clearViews()
    let h: CGFloat = step == .welcome ? 160 : 280
    let track = steps.contains(.trackpad)
    let scale = min(1, bounds.width / 800, bounds.height / (h + 325))
    content.frame = CGRect(center: bounds.center, 760 * scale, (h + 285) * scale)
    content.bounds = CGRect(x: 0, y: 0, width: 760, height: h + 285)
    let art = content.put(Surface(), CGRect(x: 100, y: 0, width: 560, height: h))
    switch step {
    case .mode:
      let modes = LauncherMode.allCases
      for (i, m) in modes.enumerated() {
        let card = art.glass(CGRect(x: CGFloat(i) * 270 + 16, y: 36, width: 252, height: 204), 24)
        let full = m == .fullScreen
        let grid = card.put(
          Surface(), CGRect(center: CGPoint(x: 126, y: 84), full ? 222 : 100, 134))
        grid.fill(.white.withAlphaComponent(0.10), 14)
        let columns = full ? 5 : 3
        for j in 0..<(full ? 15 : 12) {
          let icon = NSWorkspace.shared.icon(
            forFile: "/System/Applications/" + TourScene.names[j % 10] + ".app")
          let spacing: CGFloat = full ? 41 : 29
          let x = grid.bounds.midX + CGFloat(j % columns - columns / 2) * spacing
          grid.put(
            NSImageView(image: icon),
            CGRect(
              center: CGPoint(x: x, y: CGFloat(j / columns) * spacing + (full ? 26 : 23)), spacing,
              spacing)
          ).imageScaling = .scaleProportionallyUpOrDown
        }
        let selected = LauncherMode.current() == m
        card.label(
          (selected ? "✓  " : "") + m.title, CGRect(x: 6, y: 164, width: 240, height: 30), 16,
          .semibold)
        card.fill(selected ? .controlAccentColor.withAlphaComponent(0.23) : .clear, 24)
        let choose = card.button("", card.bounds) { [weak self] in
          UserDefaults.standard.set(m.rawValue, forKey: LauncherMode.key)
          self?.refresh()
        }
        choose.isBordered = false
        choose.setAccessibilityLabel(m.title)
      }
    case .icon:
      let dock = art.glass(CGRect(center: art.bounds.center, 394, 94).offsetBy(dx: 0, dy: -65), 28)
      for (i, name) in ["Mail", "Photos", "", "Music", "Notes"].enumerated() {
        let image =
          name.isEmpty
          ? board.iconChoice.image
          : NSWorkspace.shared.icon(forFile: "/System/Applications/" + name + ".app")
        let size: CGFloat = name.isEmpty ? 78 : 72
        let icon = dock.put(
          NSImageView(image: image),
          CGRect(center: CGPoint(x: 197 + CGFloat(i - 2) * 76, y: 47), size, size))
        icon.imageScaling = .scaleProportionallyUpOrDown
        if name.isEmpty {
          icon.wantsLayer = true
          icon.popIn(board.reduce)
        }
      }
      addIcons(to: art, board: board, at: 152) { [weak self] in self?.refresh() }
    case .dock:
      let icon = art.put(
        DragSource(image: board.iconChoice.image), CGRect(center: art.bounds.center, 142, 142))
      icon.imageScaling = .scaleProportionallyUpOrDown
      icon.setAccessibilityLabel("Rocket.app")
      icon.clipsToBounds = true
      art.put(
        NSImageView(image: NSImage(systemSymbolName: "hand.draw", accessibilityDescription: nil)!),
        CGRect(x: 264, y: 216, width: 32, height: 32))
    case .trackpad:
      let card = art.glass(CGRect(x: 80, y: 70, width: 400, height: 140))
      for (i, k) in ["Show Desktop", "Apps"].enumerated() {
        card.label(
          "\(i+1).  " + tr(k), CGRect(x: 18, y: i * 65 + 25, width: 243, height: 26), 16, .medium,
          .natural)
        card.label(tr("Off"), CGRect(x: 254, y: i * 65 + 26, width: 60, height: 22))
        card.put(Toggle(false) { _ in }, CGRect(x: 326, y: i * 65 + 19, width: 46, height: 32))
          .isEnabled = false
      }
    case .practice:
      let view = art.put(Surface(), art.bounds)
      for (i, name) in TourScene.names.enumerated() {
        view.put(
          NSImageView(
            image: NSWorkspace.shared.icon(forFile: "/System/Applications/" + name + ".app")),
          CGRect(center: TourScene.slot(i), 72, 72)
        ).imageScaling = .scaleProportionallyUpOrDown
      }
      practice.$progress.sink { [weak view] progress in
        view?.alphaValue = 0.32 + 0.68 * progress
        view?.blur(8 * (1 - progress))
      }.store(in: &view.bag)
    case .welcome:
      art.put(
        NSImageView(image: board.iconChoice.image), CGRect(center: art.bounds.center, 144, 144)
      ).imageScaling = .scaleProportionallyUpOrDown
    default: art.put(TourGrid(step, track, demonstration), art.bounds)
    }
    let title = content.label(
      step.title(trackpad: track), CGRect(x: 0, y: h + 20, width: 760, height: 46), 32, .bold)
    title.setAccessibilityRole(NSAccessibility.Role(rawValue: "AXHeading"))
    let detail = NSTextField(wrappingLabelWithString: step.detail(trackpad: track))
    detail.font = .systemFont(ofSize: 16)
    detail.alignment = .center
    detail.textColor = .white.withAlphaComponent(0.82)
    content.put(detail, CGRect(x: 6, y: h + 74, width: 748, height: 69))
    for i in steps.indices {
      let x = 380 + CGFloat(2 * i - steps.count + 1) * 6.5
      content.put(Surface(), CGRect(center: CGPoint(x: x, y: h + 150), 6, 6)).fill(
        .white.withAlphaComponent(i == index ? 0.7 : 0.16), 3)
    }
    let final = index == steps.count - 1
    let titleKey = final ? "Open Rocket" : step == .trackpad ? "Open Trackpad Settings" : "Continue"
    let primary = ActionButton(tr(titleKey)) { [weak self] in
      guard let self else { return }
      if final {
        self.done()
      } else if self.step == .trackpad {
        self.openSettings(AXIsProcessTrusted())
      } else {
        self.advance(1)
      }
    }
    let w = max(146, primary.intrinsicContentSize.width + 30)
    let x = (760 - w - (index > 0 ? 120 : 0)) / 2
    if index > 0 {
      content.button(tr("Back"), CGRect(x: x, y: h + 175, width: 108, height: 42)) { [weak self] in
        self?.advance(-1)
      }
    }
    content.put(primary, CGRect(x: x + (index > 0 ? 120 : 0), y: h + 175, width: w, height: 42))
    primary.keyEquivalent = "\r"
    primary.bezelStyle = .glass
    primary.bezelColor = .controlAccentColor
    if !final {
      let setup = step == .trackpad
      let extra = setup ? !AXIsProcessTrusted() : step.demo && !board.reduce
      if extra {
        content.button(
          setup ? GestureSettings.permissionTitle() : tr("Replay"),
          CGRect(x: 62, y: h + 232, width: 308, height: 34)
        ) { [weak self] in
          if setup { self?.openSettings(true) } else { self?.refresh() }
        }.isBordered = false
      }
      let skip = content.button(
        tr(setup ? "Continue" : "Skip Setup"),
        CGRect(x: extra ? 380 : 260, y: h + 232, width: 240, height: 34)
      ) { [weak self] in
        if setup { self?.advance(1) } else { self?.done() }
      }
      skip.isBordered = false
      skip.keyEquivalent = "\u{1b}"
    }
    content.popIn(board.reduce)
  }
  func openSettings(_ guided: Bool) {
    if !settings(guided) {
      content.label(
        tr("Open System Settings → Trackpad manually."),
        CGRect(x: 0, y: content.bounds.height - 18, width: 760, height: 18))
    }
  }
}
