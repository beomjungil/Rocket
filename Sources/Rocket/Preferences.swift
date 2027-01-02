import AppKit
import Combine
import UniformTypeIdentifiers

extension Board {
  func setPinch() { UserDefaults.standard.set(pinchEnabled, forKey: "pinchEnabled") }
}
@MainActor final class DialogHost: Surface {
  let board: Board
  let glass = NSGlassEffectView()
  var panel: Surface?
  var id = ""
  init(_ b: Board) {
    board = b
    super.init(frame: .zero)
    if LauncherMode.current() == .fullScreen { fill(.black.withAlphaComponent(0.28)) }
    addSubview(glass)
    glass.cornerRadius = 30
    glass.tintColor = NSColor.black.withAlphaComponent(0.36)
    tap = { b.back() }
    refresh()
  }
  required init?(coder: NSCoder) { fatalError() }
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard frame.contains(point) else { return nil }
    if !glass.frame.contains(convert(point, from: superview)) { return self }
    return super.hitTest(point)
  }
  override func mouseDown(with event: NSEvent) {
    if !glass.frame.contains(convert(event.locationInWindow, from: nil)) { board.back() }
  }
  func refresh() {
    let next =
      board.pending.map { "trash" + $0.id } ?? board.customizing.map { "style" + $0.id }
      ?? "settings"
    guard id != next else { return }
    id = next
    if let tile = board.pending {
      panel = ReviewView(board, tile)
    } else if let tile = board.customizing {
      panel = StyleEditor(board, tile)
    } else {
      panel = SettingsView(board)
    }
    glass.contentView = panel
    needsLayout = true
  }
  override func layout() {
    super.layout()
    let w: CGFloat = board.pending != nil ? 560 : 526
    let h: CGFloat = board.customizing != nil ? 430 : 602
    let rect = CGRect(
      center: bounds.center, min(w, max(1, bounds.width - 24)), min(h, max(1, bounds.height - 32)))
    if glass.frame != rect {
      glass.frame = rect
      panel?.frame = glass.bounds
      glass.wantsLayer = true
      glass.popIn(board.reduce)
    }
  }
}
@MainActor final class SettingsView: Surface {
  let b: Board
  var tab = 0
  var doc = Surface()
  var y: CGFloat = 0
  var lastSize = CGSize.zero
  var proposed: Layout?
  var original: Layout?
  var imported = false
  var work = false
  var scroll: CGFloat = 0
  var w: CGFloat { doc.bounds.width }
  init(_ board: Board) {
    b = board
    super.init(frame: .zero)
    observe(board.cloud) { [weak self] in if self?.tab == 2 { self?.drawForm() } }
    observe(Updates.shared) { [weak self] in if self?.tab == 3 { self?.drawForm() } }
    observe(Integrations.shared) { [weak self] in if self?.tab == 0 { self?.drawForm() } }
    board.$layout.dropFirst().removeDuplicates().receive(on: DispatchQueue.main).sink {
      [weak self] _ in self?.drawForm()
    }.store(in: &bag)
  }
  required init?(coder: NSCoder) { fatalError() }
  override func layout() {
    super.layout()
    if lastSize != bounds.size {
      lastSize = bounds.size
      drawForm()
    }
  }
  func drawForm() {
    guard bounds.width > 100, bounds.height > 120 else { return }
    let offset = doc.enclosingScrollView?.contentView.bounds.minY ?? 0
    clearViews()
    let names = [tr("General"), tr("Grid"), tr("Manage"), "Rocket"]
    let symbols = ["gearshape", "square.grid.3x3", "folder", "info.circle"]
    let width = (bounds.width - 142) / 4
    for i in names.indices {
      let item = button(
        names[i], CGRect(x: 16 + CGFloat(i) * (width + 4), y: 14, width: width, height: 56)
      ) { [weak self] in
        guard let self else { return }
        self.tab = i
        Integrations.shared.recording = false
        self.doc = Surface()
        self.drawForm()
      }
      item.image = NSImage(systemSymbolName: symbols[i], accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: 19, weight: .regular))
      item.imagePosition = .imageAbove
      item.isBordered = false
      item.wantsLayer = true
      item.layer?.cornerRadius = 12
      item.font = .systemFont(ofSize: 12, weight: .medium)
      item.setAccessibilitySelected(i == tab)
      if i == tab { item.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.12).cgColor }
    }
    let done = ActionButton(tr("Done")) { [b] in b.configure() }
    let dw = min(90, max(56, done.intrinsicContentSize.width))
    put(done, CGRect(x: bounds.width - 18 - dw, y: 29, width: dw, height: 26))
    done.keyEquivalent = "\r"
    done.bezelColor = .controlAccentColor
    put(NSBox(), CGRect(x: 0, y: 82, width: bounds.width, height: 1)).boxType = .separator
    let area = CGRect(x: 18, y: 86, width: bounds.width - 36, height: bounds.height - 104)
    doc = scrollBody(area, height: area.height)
    y = 20
    switch tab {
    case 0: general()
    case 1: grid()
    case 2: manage()
    default: about()
    }
    doc.frame.size.height = max(area.height, y + 14)
    doc.scroll(CGPoint(x: 0, y: min(offset, max(0, doc.frame.height - area.height))))
  }
  func heading(_ key: String) {
    doc.label(tr(key), CGRect(x: 11, y: y + 26, width: w - 22, height: 20), 13, .semibold, .natural)
    y += 49
  }
  func row(_ key: String, _ control: NSView, width: CGFloat) {
    let line = doc.put(Surface(), CGRect(x: 0, y: y, width: w, height: 38))
    line.fill(.white.withAlphaComponent(0.045), 6)
    let title = tr(key)
    let field = line.label(
      title, CGRect(x: 10, y: 10, width: w - width - 28, height: 19), 13, .regular, .natural)
    field.toolTip = title
    control.setAccessibilityLabel(title)
    line.put(control, CGRect(x: w - width - 10, y: 6, width: width, height: 26))
    y += 39
  }
  func toggle(_ key: String, _ on: Bool, _ run: @escaping (Bool) -> Void) {
    row(key, Toggle(on, run), width: 42)
  }
  func action(_ key: String, _ run: @escaping () -> Void) {
    let v = doc.button(tr(key), CGRect(x: 0, y: y, width: w, height: 36), run)
    v.bezelStyle = .glass
    y += 40
  }
  func note(_ text: String) {
    let label = NSTextField(wrappingLabelWithString: text)
    label.textColor = .secondaryLabelColor
    label.font = .systemFont(ofSize: 12)
    label.preferredMaxLayoutWidth = w - 24
    let h = max(18, label.fittingSize.height)
    doc.put(label, CGRect(x: 12, y: y + 4, width: w - 24, height: h))
    y += h + 12
  }
  func general() {
    let modes = LauncherMode.allCases
    row(
      "View Mode",
      Segment(modes.map(\.title), modes.firstIndex(of: LauncherMode.current()) ?? 0) { i in
        UserDefaults.standard.set(modes[i].rawValue, forKey: LauncherMode.key)
      }, width: 184)
    let langs = [""] + RocketLanguage.available
    let code = UserDefaults.standard.string(forKey: RocketLanguage.key) ?? ""
    row(
      "Language",
      Picker(
        langs.map { $0.isEmpty ? tr("System Default") : RocketLanguage.name($0) },
        langs.firstIndex(of: code) ?? 0
      ) { [weak self] index in
        RocketLanguage.choose(langs[index])
        (NSApp.delegate as? Controller)?.updateMenu()
        self?.b.focus += 1
        self?.drawForm()
      }, width: 158)
    heading("Open Rocket")
    let input = Integrations.shared
    let shortcuts = Surface()
    let reset = input.shortcut != .standard || !input.registered
    shortcuts.button(
      input.recording ? tr("Press a shortcut…") : input.shortcutTitle,
      CGRect(x: 0, y: 0, width: reset ? 122 : 190, height: 26)
    ) { input.recording.toggle() }
    if reset {
      shortcuts.button(tr("Reset"), CGRect(x: 126, y: 0, width: 64, height: 26)) {
        input.recording = false
        input.register(.standard)
      }
    }
    row("Record Shortcut", shortcuts, width: 190)
    if input.failed { note(tr("Shortcut unavailable")) }
    let corners = HotCorner.allCases
    row(
      "Hot Corner",
      Picker(corners.map(\.title), corners.firstIndex(of: input.corner) ?? 0) {
        input.corner = corners[$0]
      }, width: 184)
    toggle("Pinch with thumb and three fingers", b.pinchEnabled) { [weak self, b] flag in
      b.pinchEnabled = flag
      b.setPinch()
      self?.drawForm()
    }
    do {
      let open = ActionButton(tr("Open Trackpad Settings")) { [b] in
        b.close()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.33) { _ = GestureSettings.open() }
      }
      row(
        b.deviceCount == 0 ? "Trackpad unavailable" : "", open,
        width: min(w * 0.65, max(166, open.intrinsicContentSize.width + 10)))

    }
    heading("Apps")
    toggle("Show running apps", AppStatus.shared.showRunning) { AppStatus.shared.showRunning = $0 }
    note(tr("Option-drag an app to Finder."))
  }
  func grid() {
    let x = b.layout.columns
    let l = b.layout.rows
    row(
      "Columns",
      Picker((4...12).map(String.init), x - 4) { [b] i in b.update { $0.resize(i + 4, l) } },
      width: 94)
    row(
      "Rows", Picker((3...8).map(String.init), l - 3) { [b] i in b.update { $0.resize(x, i + 3) } },
      width: 94)
    func range(
      _ name: String, _ path: WritableKeyPath<GridAppearance, Double>, _ limits: ClosedRange<Double>
    ) {
      let value = b.layout.appearance[keyPath: path]
      let slider = RangeControl(value, limits) { [b] newValue in
        b.update { $0.appearance[keyPath: path] = (newValue * 100).rounded() / 100 }
      }
      slider.toolTip = "\(Int((value*100).rounded()))%"
      row(name, slider, width: 210)
    }
    range("Icon Size", \.scale, 0.6...1.25)
    range("Spacing", \.spacing, 0.78...1.1)
    range("Background Blur", \.blur, 0...1)
    action("Reset") { [b] in b.update { $0.appearance = GridAppearance() } }
    heading("Rocket icon")
    addIcons(to: doc, board: b, at: y) { [weak self] in self?.drawForm() }
    y += 104
    if b.iconSaveFailed { note(tr("Couldn’t save the icon to Rocket.app.")) }
  }
  func manage() {
    heading("Grid")
    if let proposed, original == b.layout {
      note(
        "\(proposed.columns) × \(proposed.rows) · \(tr("Apps")) \(proposed.all.flatMap(\.apps).count) · \(tr("Hidden Apps")) \(proposed.hidden.count)"
      )
      note(proposed.all.filter(\.folder).map(\.name).joined(separator: " · "))
      action(imported ? "Restore" : "Group by Category") { [weak self, b] in
        guard self?.original == b.layout else { return }
        self?.proposed = nil
        b.update { $0 = proposed }
        self?.drawForm()
      }
      action("Cancel") { [weak self] in
        self?.proposed = nil
        self?.drawForm()
      }
    } else {
      action("Group by Category") { [weak self, b] in
        guard let self, !self.work else { return }
        self.work = true
        let snapshot = b.layout
        Task {
          let grouped = await Task.detached { snapshot.grouped(by: Layout.category) }.value
          self.work = false
          self.original = snapshot
          self.proposed = grouped
          self.imported = false
          self.drawForm()
        }
      }
      action("Back Up Layout…") { [weak self] in self?.chooseFile(true) }
      action("Restore…") { [weak self] in self?.chooseFile(false) }
    }
    if !b.layout.hidden.isEmpty {
      heading("Hidden Apps")
      for tile in b.layout.hidden.compactMap({ b.library.catalog[$0] }).sorted(by: {
        $0.name < $1.name
      }) {
        row(
          b.library.title(tile),
          ActionButton(tr("Restore")) { [b] in b.update { $0.reveal(tile) } }, width: 100)
      }
    }
    heading("Smart Folders")
    for rule in SmartRule.allCases {
      toggle(rule.title, b.layout.placements.contains { $0.rule == rule }) { [b] flag in
        b.update { $0.setSmart(rule, enabled: flag, page: b.page) }
      }
    }
    note(tr("Smart folders update automatically. Apps stay in their original locations."))
    heading("iCloud Drive")
    let cloud = b.cloud
    if cloud.failure {
      note(tr("Sync paused. Check the folder and resolve any iCloud Drive file conflicts."))
    }
    if cloud.busy {
      note("…")
      return
    }
    if !cloud.connected {
      note(
        tr(
          "Choose the same private iCloud Drive folder on each Mac to sync your layout and custom icons."
        ))
      action("Choose Folder…") { [b] in cloud.choose(b) }
    } else {
      if cloud.conflict != nil && !cloud.failure {
        note(tr("Layouts differ. Choose which one to keep."))
        action("Use This Mac") { [b] in cloud.start(b, choice: .local) }
        action("Use iCloud Drive") { [b] in cloud.start(b, choice: .remote) }
      } else if cloud.checked && !cloud.failure {
        note(tr("Layout saved in the selected folder."))
      }
      action("Sync Now") { [b] in cloud.start(b) }
      action("Disconnect") { cloud.disconnect() }
    }
  }
  func chooseFile(_ saving: Bool) {
    guard let window else { return }
    let panel: NSSavePanel = saving ? NSSavePanel() : NSOpenPanel()
    panel.allowedContentTypes = [.json]
    panel.nameFieldStringValue = "Rocket.json"
    panel.beginSheetModal(for: window) { [weak self] response in
      guard let self, response == .OK, let url = panel.url else { return }
      do {
        if saving {
          let data = try JSONEncoder().encode(self.b.layout)
          guard data.count <= CloudFile.limit else { throw CocoaError(.fileWriteOutOfSpace) }
          try data.write(to: url, options: .atomic)
        } else {
          let f = try FileHandle(forReadingFrom: url)
          defer { try? f.close() }
          guard let data = try f.read(upToCount: CloudFile.limit + 1), data.count <= CloudFile.limit
          else { throw CocoaError(.fileReadCorruptFile) }
          self.proposed = try Layout.restore(data, catalog: self.b.library.catalog)
          self.original = self.b.layout
          self.imported = true
          self.drawForm()
        }
      } catch { NSApp.presentError(error) }
    }
  }
  func about() {
    doc.put(
      NSImageView(image: b.iconChoice.image), CGRect(x: w / 2 - 45, y: 6, width: 90, height: 90))
    let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    doc.label("Rocket \(v)", CGRect(x: 0, y: 98, width: w, height: 30), 19, .semibold)
    y = 146
    let u = Updates.shared
    toggle("Automatically check for updates", u.checks) { u.setChecks($0) }
    let auto = Toggle(u.installs) { u.setInstalls($0) }
    auto.isEnabled = u.checks
    row("Automatically download and install updates", auto, width: 42)
    let check = doc.button(tr("Check for Updates…"), CGRect(x: 0, y: y, width: w, height: 36)) {
      u.check()
    }
    check.isEnabled = u.canCheck
    y += 62
    action("Replay Welcome Tour") { [b] in b.replayWelcome() }
  }
}
@MainActor final class Segment: NSSegmentedControl {
  var selectIndex: ((Int) -> Void)?
  convenience init(_ names: [String], _ index: Int, _ run: @escaping (Int) -> Void) {
    self.init(labels: names, trackingMode: .selectOne, target: nil, action: nil)
    selectedSegment = index
    selectIndex = run
    target = self
    action = #selector(pick)
    segmentDistribution = .fillEqually
  }
  @objc func pick() { selectIndex?(selectedSegment) }
}
@MainActor func addIcons(
  to view: NSView, board: Board, at y: CGFloat, refresh: @escaping () -> Void
) {
  let choices: [RocketIcon] = [.silverRocket, .launchpad, .apps]
  let w = view.bounds.width / 3
  for (i, icon) in choices.enumerated() {
    let x = CGFloat(i) * w
    let card = view.put(Surface(), CGRect(x: x + 4, y: y, width: w - 8, height: 96))
    card.fill(.white.withAlphaComponent(0.07), 16)
    if board.iconChoice == icon {
      card.layer?.borderWidth = 2
      card.layer?.borderColor = NSColor.controlAccentColor.cgColor
    }
    card.put(NSImageView(image: icon.image), CGRect(x: w / 2 - 37, y: 5, width: 66, height: 66))
      .imageScaling = .scaleProportionallyUpOrDown
    card.label(icon.title, CGRect(x: 4, y: 70, width: w - 16, height: 20))
    let btn = card.button("", card.bounds) {
      board.chooseIcon(icon)
      refresh()
    }
    btn.isBordered = false
    btn.setAccessibilityLabel(icon.title)
  }
}
