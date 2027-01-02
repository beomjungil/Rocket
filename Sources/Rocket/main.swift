import Combine
import CoreServices
import AppKit

final class Panel: NSWindow { override var canBecomeKey: Bool { true } }
@MainActor final class Controller: NSObject, NSApplicationDelegate {
  // Leave space above Droppy panels (100, 1000 and 1001).
  static let overlayLevel = NSWindow.Level(
    rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)) + 100)
  let b = Board()
  var startupCatalog: Task<[Tile], Never>?
  private weak var launcher: LauncherView?
  private weak var fullContent: NSView?
  lazy var compactModel = CompactModel(b)
  var compact = false
  var dockPoint: CGPoint?
  private(set) var openingCorner: HotCorner = .off
  private let welcome = WelcomeController()
  private var needsWelcome = false

  private func startWelcome() {
    tracking = nil
    if b.visible {
      generation += 1
      b.visible = false
      let token = generation
      NSAnimationContext.runAnimationGroup { context in
        context.duration = b.reduce ? 0.14 : 0.46
        context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        panel.animator().alphaValue = 0
      } completionHandler: { [weak self] in
        MainActor.assumeIsolated {
          guard let self, self.generation == token else { return }
          self.panel.orderOut(nil)
        }
      }
    }
    welcome.present(board: b) { [weak self] in
      self?.needsWelcome = false
      self?.show()
    }
  }
  let panel = Panel(
    contentRect: .zero, styleMask: [.borderless, .fullSizeContentView], backing: .buffered,
    defer: true)
  private var observers = Set<AnyCancellable>()
  var generation = 0
  var dockSession = false
  var finderCopy = false
  var dockEdge = DockEdge.bottom
  private var openingFocus: OpeningFocus?
  private var compactClick = CompactClick()
  private var outsideMonitor: Any?

  private func monitorOutsideClicks(_ enabled: Bool) {
    if let outsideMonitor { NSEvent.removeMonitor(outsideMonitor) }
    outsideMonitor = nil
    guard enabled else { return }
    let openedAt = ProcessInfo.processInfo.systemUptime
    outsideMonitor = NSEvent.addGlobalMonitorForEvents(
      matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
    ) { [weak self] event in
      guard let self, event.timestamp >= openedAt, self.compact, self.b.visible,
        !self.b.settings, self.b.pending == nil, self.panel.attachedSheet == nil else { return }
      self.dismiss()
    }
  }

  private var applicationMonitor: ApplicationMonitor?
  private var rescan: Task<Void, Never>?
  private var lastScan = Date.distantPast
  private var lastDiscovered = [String: Tile]()
  func watchApplications(since event: FSEventStreamEventId) {
    applicationMonitor = ApplicationMonitor(paths: Library.applicationPaths, since: event) {
      [weak self] in self?.scheduleScan()
    }
  }

  private var defersCatalogChange: Bool {
    lastScan == .distantPast || b.cleaning || b.drag != nil || tracking != nil || dockSession
      || b.pending != nil || b.customizing != nil
      || (b.visible && (b.editing || b.organizing || b.settings || (compact && compactModel.editing)))
  }

  private func scheduleScan() {
    rescan?.cancel()
    rescan = Task { @MainActor [weak self] in
      do {
        try await Task.sleep(for: .milliseconds(160))
        guard let self else { return }
        // Read a fresh snapshot after editing finishes, never during a drag.
        while self.defersCatalogChange {
          try await Task.sleep(for: .milliseconds(250))
        }
        let apps = await Task.detached(priority: .utility) { Library.discover() }.value
        try Task.checkCancellation()
        if self.defersCatalogChange {
          self.scheduleScan()
          return
        }
        self.rescan = nil
        self.refresh(discovered: apps)
      } catch { return }
    }
  }
  private var tracking: (device: UInt, inward: Bool)?
  let backdrop = NSVisualEffectView()
  func updateMenu() {
    let bar = NSMenu()
    let app = NSMenu()
    bar.addItem(withTitle: "Rocket", action: nil, keyEquivalent: "").submenu = app
    app.addItem(
      withTitle: Integrations.shared.registered ? "Rocket   " + Integrations.shared.shortcutTitle : "Rocket", action: #selector(toggle),
      keyEquivalent: ""
    ).target = self
    app.addItem(
      withTitle: tr("Quit Rocket", "Rocket 종료"), action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
    let edit = NSMenu()
    bar.addItem(withTitle: tr("Edit"), action: nil, keyEquivalent: "").submenu = edit
    for (title, action, key) in [
      ("Undo", "undo:", "z"), ("Redo", "redo:", "Z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"),
      ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a"),
    ] {
      edit.addItem(withTitle: tr(title), action: Selector(action), keyEquivalent: key)
    }
    NSApp.mainMenu = bar
  }
  private func installFullScreen() {
    panel.appearance = NSAppearance(named: .darkAqua)
    let container = NSView(frame: panel.contentLayoutRect.isEmpty ? (NSScreen.main?.frame ?? .zero) : panel.contentLayoutRect)
    fullContent = container
    container.wantsLayer = true
    backdrop.material = .fullScreenUI
    backdrop.blendingMode = .behindWindow
    backdrop.state = .active
    backdrop.frame = container.bounds
    backdrop.autoresizingMask = [.width, .height]
    container.addSubview(backdrop)
    let host = LauncherView(b)
    launcher = host

    host.frame = container.bounds
    host.autoresizingMask = [.width, .height]
    container.addSubview(host)
    panel.contentView = container
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    let defaults = UserDefaults.standard
    if defaults.data(forKey: "layout") == nil,
      let previous = UserDefaults(suiteName: "local.beomjungil.Orbit")?.data(forKey: "layout")
    {
      defaults.set(previous, forKey: "layout")
    }
    Updates.shared.start()
    b.applyIcon()
    b.deviceCount = Trackpad.shared.start()
    UserDefaults.standard.set(b.deviceCount, forKey: "trackpadDevices")
    panel.level = Self.overlayLevel
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
    panel.isReleasedWhenClosed = false
    panel.alphaValue = 0
    panel.animationBehavior = .none
    b.close = { [weak self] in self?.dismiss() }
    b.$pending.removeDuplicates().dropFirst().sink { [weak self] value in
      guard let self, self.compact, self.b.visible else {return}
      DispatchQueue.main.async { [weak self] in
        guard let self, self.b.pending == value else {return}
        self.reviewChanged()
      }
    }.store(in: &observers)
    b.$settings.removeDuplicates().dropFirst().sink { [weak self] value in
      DispatchQueue.main.async {
        guard let self, self.b.settings == value else { return }
        self.settingsChanged()
      }
    }.store(in: &observers)
    NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] e in
      guard let self, self.compact, self.b.visible, !self.b.settings, self.b.pending == nil, e.window === self.panel,
        !self.panel.contentLayoutRect.insetBy(dx:16,dy:16).contains(e.locationInWindow) else {return e}
      self.dismiss()
      return nil
    }
    b.$layout.map { $0.appearance.blur }.removeDuplicates()
      .sink { [weak self] in self?.backdrop.alphaValue = $0 }.store(in: &observers)
    b.$visible.sink { [weak self] visible in
      self?.monitorOutsideClicks(visible && self?.compact == true)
      if !visible { Integrations.shared.recording = false }
      AppStatus.shared.display(visible)
    }.store(in: &observers)
    Integrations.shared.start()
    updateMenu()
    NSEvent.addLocalMonitorForEvents(matching: .leftMouseDragged) { [weak self] event in
      self?.transferToDock(event) == true ? nil : event
    }
    NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .scrollWheel, .magnify]) {
      [weak self] e in
      guard let self, self.panel.isKeyWindow, self.b.visible, !self.dockSession, self.panel.attachedSheet == nil else { return e }
      if e.type == .keyDown && self.b.settings && Integrations.shared.recording {
        Integrations.shared.capture(e)
        return nil
      }
      if self.compact && !self.b.settings && self.b.pending == nil {
        guard e.type == .keyDown else { return e }
        if let field = self.panel.firstResponder as? NSTextView, field.hasMarkedText() { return e }
        if self.compactModel.all,
           e.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
          switch e.keyCode {
          case 125, 126:
            self.compactModel.moveSelection(e.keyCode == 125 ? 1 : -1)
            return nil
          case 36, 76:
            if !e.isARepeat { self.compactModel.launchSelection() }
            return nil
          default: break
          }
        }
        if e.keyCode == 53 {
          self.compactModel.back()
          return nil
        }
        if e.modifierFlags.contains(.command), e.keyCode == 43 {self.b.configure(); return nil}
        return e
      }
      if self.b.customizing != nil && e.type != .keyDown { return e }
      if self.tracking != nil && e.type != .keyDown { return nil }
      if self.b.cleaning && e.type == .magnify { return nil }
      if self.b.pending != nil && e.type != .keyDown { return e }
      if e.type == .scrollWheel {
        if self.b.settings { return e }
        self.b.wheel(e)
        return nil
      }
      if e.type == .magnify {
        if !self.b.pinchEnabled && e.magnification > 0.025 { self.dismiss() }
        return nil
      }
      return self.b.key(e) ? nil : e
    }
    #if DEBUG
      if CommandLine.arguments.contains("--verify-workflow") {
        installFullScreen()
        runSmokeTest()
        return
      }
    #endif
    needsWelcome = WelcomeStep.pending(defaults)
    b.replayWelcome = { [weak self] in self?.startWelcome() }
    let background = CommandLine.arguments.contains("--background")
    if needsWelcome && !background { startWelcome() }
    let discovery = startupCatalog
    startupCatalog = nil
    Task { @MainActor [weak self] in
      let apps = await discovery?.value
      // A Dock reopen, shortcut or gesture may have presented Rocket already.
      guard let self, self.generation == 0, !self.b.visible else { return }
      self.refresh(discovered: apps)
      if background {
        self.b.cloud.start(self.b)
        if !self.needsWelcome, LauncherMode.current() == .fullScreen, let screen = NSScreen.main {
          self.resize(screen)
          self.installFullScreen()
          self.panel.contentView?.layoutSubtreeIfNeeded()
        }
      } else if !self.welcome.active && !self.needsWelcome {
        self.show(fromLaunch: true)
      }
    }
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    guard !welcome.returnFromSettings() else { return false }
    if compact && !b.settings && b.pending == nil && !welcome.active {
      if compactClick.alreadyHandled() { return false }
      if b.visible {
        // A Launch Services activation retry is not a second Dock click.
        guard panel.attachedSheet == nil,
          CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown) < 1
        else { return false }
        dismiss()
        return false
      }
    }
    if !b.visible { show(fromLaunch: true) }
    return false
  }
  func applicationDidResignActive(_ notification: Notification) {
    guard b.visible, !b.cleaning, !dockSession, panel.attachedSheet == nil else { return }
    guard let openingFocus else { dismiss(); return }
    // Dock can temporarily hand focus back to the previous app. Let AppKit
    // complete that handoff before requesting activation again.
    let token = generation
    DispatchQueue.main.async { [weak self] in
      guard let self, self.generation == token, self.b.visible, !self.b.cleaning,
        !NSApp.isActive else { return }
      var focus = self.openingFocus ?? openingFocus
      guard focus.claimRetry(input: OpeningFocus.inputCount()) else {
        self.dismiss()
        return
      }
      self.openingFocus = focus
      self.panel.makeKeyAndOrderFront(nil)
      requestActivation()
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
        guard let self, self.generation == token, self.b.visible, !self.b.cleaning,
          !NSApp.isActive else { return }
        self.dismiss()
      }
    }
  }
  func applicationDidChangeScreenParameters(_ notification: Notification) {
    welcome.resize()
    if b.visible, let screen = panel.screen {
      if compact {
        dockPoint = nil
        if b.pending == nil { settingsChanged() }
      } else { resize(screen) }
    }
  }
  func resize(_ screen: NSScreen) {
    b.width = screen.frame.width
    b.height = screen.frame.height
    if panel.frame != screen.frame { panel.setFrame(screen.frame, display: panel.isVisible) }
  }
  func enterCorner(_ corner: HotCorner, on screen: NSScreen) {
    guard !welcome.active, tracking == nil, b.drag == nil, !b.settings,
      b.customizing == nil, b.pending == nil else { return }
    toggleLauncher(corner: corner, screen: screen)
  }
  @objc func toggle() { toggleLauncher() }
  private func toggleLauncher(corner: HotCorner = .off, screen: NSScreen? = nil) {
    if dockSession || panel.attachedSheet != nil || b.cleaning || welcome.shortcut() { return }
    if b.visible { dismiss() } else { show(corner: corner, on: screen) }
  }
  func refresh(discovered: [Tile]? = nil) {
    if let discovered {
      let snapshot = Dictionary(discovered.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
      defer { lastScan = Date() }
      guard lastScan == .distantPast || b.needsScan || snapshot != lastDiscovered else { return }
      lastDiscovered = snapshot
      b.reloadApplications(discovered)
      if compact && b.visible { compactModel.prepare(preservingContext: true) }
    } else if lastScan == .distantPast {
      refresh(discovered: Library.discover())
    } else if rescan == nil && (b.needsScan || Date().timeIntervalSince(lastScan) > 30) {
      scheduleScan()
    }
  }
  func pinch(_ event: Pinch.Event, device: UInt) {
    guard !dockSession, panel.attachedSheet == nil, !b.visible || (!b.settings && b.customizing == nil) else { return }
    if welcome.active { welcome.pinch(event, device: device); return }
    if needsWelcome {
      switch event {
      case .began(let inward):
        if inward && b.pinchEnabled && tracking == nil { tracking = (device, true) }
      case .ended(let commit):
        guard tracking?.device == device else { return }
        tracking = nil
        if commit { startWelcome() }
      case .progress: break
      }
      return
    }
    switch event {
    case .began(let inward):
      guard !b.cleaning, b.pinchEnabled, tracking == nil, inward != b.visible, b.drag == nil else {
        return
      }
      b.entrance.stop()

      tracking = (device, inward)
      if inward { show() }
    case .progress(let value):
      guard let tracking, tracking.device == device else { return }
      let progress = tracking.inward ? value : 1 - value
      // No interpolation while fingers are down. Reversing the pinch reverses every effect.
      panel.alphaValue = progress
      if !b.reduce { b.entrance.spread = 1 - progress }
    case .ended(let commit):
      guard let gesture = tracking, gesture.device == device else { return }
      tracking = nil
      if gesture.inward == commit {
        animate(opening: true, settling: true)
        if Date().timeIntervalSince(lastScan) > 30 {
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, self.b.visible, self.b.drag == nil, self.b.normal, !self.b.settings, !self.b.organizing, self.tracking == nil
            else { return }
            self.refresh()
          }
        }
      } else {
        dismiss(settling: true)
      }
    }
  }
  func show(fromLaunch: Bool = false, corner: HotCorner = .off, on target: NSScreen? = nil) {
    if needsWelcome || welcome.active { startWelcome(); return }
    generation += 1
    b.entrance.stop()
    guard
      let screen = target ?? NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
        ?? NSScreen.main
    else { return }
    if tracking == nil || b.layout.pages.isEmpty || b.needsScan { refresh() }
    b.cloud.start(b)
    panel.makeFirstResponder(nil)
    b.query = ""
    b.page = 0
    b.home = 0
    b.group = nil
    b.slide.reset()
    b.settings = false
    b.customizing = nil
    if b.pending != nil { b.finishReview() }
    b.selected = nil
    b.drag = nil
    b.target = nil
    b.overview = false
    b.editing = false
    b.organizing = false
    b.marked.removeAll()
    let orientation = UserDefaults.standard.persistentDomain(forName: "com.apple.dock")?["orientation"]
    dockEdge = DockEdge(rawValue: orientation as? String ?? "") ?? .bottom
    openingCorner = corner
    compact = LauncherMode.current() == .compact
    if compact {
      compactClick.mark()
      let point = NSEvent.mouseLocation
      let area = screen.visibleFrame
      let nearDock = switch dockEdge {
      case .bottom: point.y < max(screen.frame.minY + 90, area.minY + 12)
      case .left: point.x < max(screen.frame.minX + 90, area.minX + 12)
      case .right: point.x > min(screen.frame.maxX - 90, area.maxX - 12)
      }
      dockPoint = fromLaunch && nearDock ? point : nil
      b.width = area.width
      b.height = area.height
      compactModel.prepare()
      presentCompact(on:screen)
    } else {
      resize(screen)
      if fullContent == nil || panel.contentView !== fullContent { installFullScreen() }
    }
    openingFocus = fromLaunch ? OpeningFocus() : nil
    NSApp.presentationOptions = compact ? [] : [.hideDock, .hideMenuBar]
    if NSApp.isHidden { NSApp.unhide(nil) }
    NSApp.activate()
    b.focus += 1
    if b.reduce { b.entrance.spread = 0 }
    b.visible = true
    if !compact { launcher?.render() }
    panel.contentView?.layoutSubtreeIfNeeded()
    if tracking == nil { animate(opening: true) }
    panel.makeKeyAndOrderFront(nil)
    panel.displayIfNeeded()
    if !NSApp.isActive { requestActivation() }
  }
  // Accessory apps can be denied a direct activation after a Dock handoff.
  // Launch Services can activate the existing process without creating a new one.
  private func requestActivation() {
    let config = NSWorkspace.OpenConfiguration()
    config.activates = true
    config.addsToRecentItems = false
    let token = generation
    NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) {
      [weak self] _, _ in
      DispatchQueue.main.async { [weak self] in
        guard let self, self.generation == token, self.b.visible else { return }
        self.panel.makeKeyAndOrderFront(nil)
        self.b.focus += 1
      }
    }
  }
  func animate(opening: Bool, settling: Bool = false, forUpdate: Bool = false) {
    b.entrance.animate(window: panel, opening: opening, reduced: b.reduce, settling: settling) {
      [weak self, token = generation] in
      guard let self, self.generation == token, opening == self.b.visible else { return }
      if opening { self.openingFocus = nil }
      else {
        self.panel.orderOut(nil)
        NSApp.presentationOptions = []
        if !forUpdate && NSApp.isActive { NSApp.hide(nil) }
      }
    }
  }
  func dismiss(settling: Bool = false, forUpdate: Bool = false) {
    tracking = nil
    guard b.visible else { return }
    openingFocus = nil
    if compact && !b.settings { compactClick.mark() }
    b.visible = false
    animate(opening: false, settling: settling, forUpdate:forUpdate)
  }
}
MainActor.assumeIsolated {
  let event = FSEventsGetCurrentEventId()
  let discovery = Task.detached(priority: .userInitiated) { Library.discover() }
  let app = NSApplication.shared
  let controller = Controller()
  controller.startupCatalog = discovery
  controller.watchApplications(since: event)
  app.delegate = controller
  app.setActivationPolicy(.accessory)
  withExtendedLifetime(controller) { app.run() }
}
