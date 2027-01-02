import AppKit

struct RemovalItem: Identifiable, Sendable {
  let url: URL
  let identity: UInt64
  let bytes: Int64?
  let selected: Bool
  let kind: String
  var id: String { url.path }
  var size: String {
    bytes.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "—"
  }
}
struct Cleaner: Sendable {
  let app: URL
  let library: URL
  let bundleID: String
  let multipleCopies: Bool
  static func allowed(_ t: Tile) -> Bool {
    !t.folder && t.id.hasSuffix(".app")
      && (t.id.hasPrefix("/Applications/") || t.id.hasPrefix(NSHomeDirectory() + "/Applications/"))
      && t.id != Bundle.main.bundlePath
  }
  init(
    app: URL,
    library: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      "Library"), multipleCopies: Bool = false
  ) {
    self.app = app
    self.library = library
    self.multipleCopies = multipleCopies
    self.bundleID = Bundle(url: app)?.bundleIdentifier ?? ""
  }
  static func identity(_ url: URL) -> UInt64? {
    guard url.standardizedFileURL.path == url.resolvingSymlinksInPath().path,
      let values = try? FileManager.default.attributesOfItem(atPath: url.path),
      values[.type] as? FileAttributeType != .typeSymbolicLink
    else { return nil }
    return (values[.systemFileNumber] as? NSNumber)?.uint64Value
  }
  static func bytes(_ url: URL) -> Int64? {
    let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey]
    guard let info = try? url.resourceValues(forKeys: Set(keys)) else { return nil }
    if info.isDirectory != true { return info.fileSize.map(Int64.init) }
    var complete = true
    guard
      let entries = FileManager.default.enumerator(
        at: url, includingPropertiesForKeys: keys,
        errorHandler: { _, _ in
          complete = false
          return true
        })
    else { return nil }
    var total: Int64 = 0
    for case let child as URL in entries {
      if Task.isCancelled { return nil }
      guard let value = try? child.resourceValues(forKeys: Set(keys)) else {
        complete = false
        continue
      }
      if value.isSymbolicLink == true {
        entries.skipDescendants()
        continue
      }
      if value.isDirectory != true { total += Int64(value.fileSize ?? 0) }
    }
    return complete ? total : nil
  }
  func scan() -> [RemovalItem] {
    var records = [RemovalItem]()
    var seen = Set<String>()
    func add(_ url: URL, _ kind: String, _ selected: Bool) {
      guard !Task.isCancelled, seen.insert(url.path).inserted, let identity = Self.identity(url)
      else { return }
      records.append(
        RemovalItem(
          url: url, identity: identity, bytes: Self.bytes(url), selected: selected, kind: kind))
    }
    guard app.pathExtension == "app", app.path != Bundle.main.bundlePath,
      !app.path.hasPrefix("/System/")
    else { return [] }
    add(app, tr("Application", "응용 프로그램"), true)
    let id = bundleID
    guard !records.isEmpty, id.contains("."), !id.hasPrefix("."), !id.contains("/"),
      !id.hasPrefix("com.apple."), id != Bundle.main.bundleIdentifier
    else { return records }
    for (folder, suffix, safe) in [
      ("Caches", "", true), ("Preferences", ".plist", true),
      ("Saved Application State", ".savedState", true),
      ("HTTPStorages", "", true), ("HTTPStorages", ".binarycookies", true), ("WebKit", "", true),
      ("Logs", "", true), ("Application Support", "", false), ("Containers", "", false),
      ("Application Scripts", "", false), ("Cookies", ".binarycookies", true),
      ("LaunchAgents", ".plist", false), ("Preferences", ".plist.lockfile", true),
    ] {
      add(
        library.appendingPathComponent(folder).appendingPathComponent(id + suffix), folder,
        safe && !multipleCopies)
    }
    let byHost = library.appendingPathComponent("Preferences/ByHost")
    for child
      in (try? FileManager.default.contentsOfDirectory(at: byHost, includingPropertiesForKeys: nil))
      ?? []
    {
      let name = child.deletingPathExtension().lastPathComponent
      if child.pathExtension == "plist", name.hasPrefix(id + "."),
        UUID(uuidString: String(name.dropFirst(id.count + 1))) != nil
      {
        add(child, "ByHost", !multipleCopies)
      }
    }
    // Name-only matches can belong to another product. Never select them implicitly.
    let name = app.deletingPathExtension().lastPathComponent
    if name.count >= 3 && !name.hasPrefix(".") {
      for folder in ["Application Support", "Caches", "Logs", "WebKit"] {
        add(
          library.appendingPathComponent(folder).appendingPathComponent(name),
          tr("Name match", "이름 일치"), false)
      }
    }
    return records
  }
  static func permissionDenied(_ error: Error) -> Bool {
    var cause: NSError? = error as NSError
    for _ in 0..<6 {
      guard let e = cause else { break }
      if e.domain == NSCocoaErrorDomain
        && [NSFileWriteNoPermissionError, NSFileReadNoPermissionError].contains(e.code)
      {
        return true
      }
      if e.domain == NSPOSIXErrorDomain && (e.code == Int(EPERM) || e.code == Int(EACCES)) {
        return true
      }
      cause = e.userInfo[NSUnderlyingErrorKey] as? NSError
    }
    return false
  }
  @MainActor static func systemTrash(_ url: URL) async throws {
    // NSWorkspace delegates the operation and any authorization UI to macOS.
    // Lower our overlay while Finder or SecurityAgent owns the prompt.
    let controller = NSApp.delegate as? Controller
    let window = controller?.panel
    let oldLevel = window?.level
    window?.level = .normal
    defer {
      if let oldLevel { window?.level = oldLevel }
      if controller?.b.visible == true {
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
      }
    }
    try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
      NSWorkspace.shared.recycle([url]) { moved, error in
        if moved.keys.contains(where: {
          $0.standardizedFileURL.path == url.standardizedFileURL.path
        }) {
          cont.resume()
        } else {
          cont.resume(throwing: error ?? CocoaError(.fileWriteNoPermission))
        }
      }
    }
  }
  func remove(
    _ selected: [RemovalItem],
    authorize: (URL) async throws -> Void = { try await Cleaner.systemTrash($0) },
    trash: (URL) throws -> Void = {
      try FileManager.default.trashItem(at: $0, resultingItemURL: nil)
    }
  ) async -> [String] {
    guard selected.first?.url == app else { return [tr("Select the application.", "앱을 선택하세요.")] }
    if !bundleID.isEmpty
      && !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    {
      return [tr("Quit the app before removing it.", "먼저 해당 앱을 종료하세요.")]
    }
    var errors = [String]()
    for item in selected {
      guard item.url == app || item.url.path.hasPrefix(library.path + "/"),
        Self.identity(item.url) == item.identity
      else {
        errors.append(String(format: tr("%@ changed or unavailable"), item.id))
        if item.url == app { break }
        continue
      }
      do {
        do { try trash(item.url) } catch {
          guard Self.permissionDenied(error), Self.identity(item.url) == item.identity else {
            throw error
          }
          try await authorize(item.url)
        }
      } catch {
        let e = error as NSError
        if (e.domain == NSCocoaErrorDomain && e.code == NSUserCancelledError)
          || (e.domain == NSOSStatusErrorDomain && [-128, -60006].contains(e.code))
          || error is CancellationError
        {
          errors.append(
            tr("Cancelled. No further items were moved.", "인증을 취소했습니다. 나머지 항목은 이동하지 않았습니다."))
          break
        }
        errors.append(item.id + " — " + error.localizedDescription)
        if item.url == app { break }
      }
    }
    return errors
  }
}

@MainActor final class ReviewView: Surface {
  let b: Board
  let tile: Tile
  var items = [RemovalItem]()
  var chosen = Set<String>()
  var loading = true, confirming = false
  var failures = [String]()
  var cleaner: Cleaner?
  var lastSize = CGSize.zero
  weak var totalLabel: NSTextField?
  var selected: [RemovalItem] { items.filter { chosen.contains($0.id) } }
  init(_ board: Board, _ tile: Tile) {
    b = board
    self.tile = tile
    super.init(frame: .zero)
    let url = URL(fileURLWithPath: tile.id)
    let paths = Array(board.library.catalog.keys)
    Task { [weak self] in
      let result = await Task.detached(priority: .userInitiated) {
        let id = Bundle(url: url)?.bundleIdentifier
        let duplicate = paths.contains {
          $0 != url.path && Bundle(path: $0)?.bundleIdentifier == id
        }
        let worker = Cleaner(app: url, multipleCopies: duplicate)
        return (worker, worker.scan())
      }.value
      guard let self, self.b.pending == tile else { return }
      self.cleaner = result.0
      self.items = result.1
      self.chosen = Set(result.1.filter(\.selected).map(\.id))
      if result.1.isEmpty { self.failures = [tr("The app is unavailable or protected.")] }
      self.loading = false
      self.refresh()
    }
  }
  required init?(coder: NSCoder) { fatalError() }
  override func layout() {
    super.layout()
    if lastSize != bounds.size {
      lastSize = bounds.size
      refresh()
    }
  }
  func refresh() {
    guard bounds.height > 210 else { return }
    clearViews()
    let w = bounds.width
    let h = bounds.height
    put(Artwork(tile, b.library), CGRect(x: 22, y: 18, width: 62, height: 62))
    label(tile.name, CGRect(x: 96, y: 28, width: w - 120, height: 28), 21, .semibold, .natural)
    let total = selected.compactMap(\.bytes).reduce(0, +)
    totalLabel = label(
      loading
        ? tr("Finding related files…")
        : ByteCountFormatter.string(fromByteCount: total, countStyle: .file),
      CGRect(x: 96, y: 56, width: w - 118, height: 22), 13, .regular, .natural)
    totalLabel?.textColor = .secondaryLabelColor
    let text =
      confirming
      ? tr("Move these items to the Trash? App data may be lost.")
      : tr("Review the selected items. Shared folders and documents are excluded.")
    let hint = NSTextField(
      wrappingLabelWithString: failures.isEmpty ? text : failures.joined(separator: "\n"))
    put(hint, CGRect(x: 24, y: 96, width: w - 48, height: failures.isEmpty ? 50 : h - 184))
    let y = h - 58
    let cancel = button(
      failures.isEmpty ? tr("Cancel") : tr("Close"), CGRect(x: w - 286, y: y, width: 98, height: 34)
    ) { [b] in b.finishReview() }
    cancel.bezelStyle = .glass
    cancel.isEnabled = !b.cleaning
    guard failures.isEmpty, !loading else { return }
    let files = confirming ? selected : items
    let doc = scrollBody(
      CGRect(x: 24, y: 145, width: w - 48, height: h - 215), height: CGFloat(files.count) * 56)
    for (i, item) in files.enumerated() {
      let top = CGFloat(i) * 56
      let check = doc.button("", CGRect(x: 0, y: top + 13, width: 26, height: 25)) {}
      check.setButtonType(.switch)
      check.state = chosen.contains(item.id) ? .on : .off
      check.setAccessibilityLabel(item.kind)
      check.isEnabled = item.id != tile.id && !confirming
      check.run = { [weak self, weak check] in
        if check?.state == .on {
          self?.chosen.insert(item.id)
        } else {
          self?.chosen.remove(item.id)
        }
        guard let self else { return }
        self.totalLabel?.stringValue = ByteCountFormatter.string(
          fromByteCount: self.selected.compactMap(\.bytes).reduce(0, +), countStyle: .file)
      }
      doc.label(
        item.kind, CGRect(x: 32, y: top + 6, width: w - 182, height: 20), 14, .semibold, .natural)
      let path = doc.label(
        (item.id as NSString).abbreviatingWithTildeInPath,
        CGRect(x: 32, y: top + 27, width: w - 96, height: 19), 11, .regular, .natural)
      path.lineBreakMode = .byTruncatingMiddle
      path.toolTip = item.id
      path.textColor = .secondaryLabelColor
      doc.label(
        item.size, CGRect(x: w - 158, y: top + 6, width: 98, height: 20), 12, .regular, .right)
    }
    if !confirming {
      button(tr("Select All"), CGRect(x: 22, y: y, width: 125, height: 34)) { [weak self] in
        self?.chosen = Set(files.map(\.id))
        self?.refresh()
      }.bezelStyle = .glass
    }
    let go = button(
      confirming ? tr("Move to Trash") : tr("Review…"),
      CGRect(x: w - 181, y: y, width: 158, height: 34)
    ) { [weak self] in
      guard let self else { return }
      if self.confirming {
        self.remove()
      } else {
        self.confirming = true
        self.refresh()
        self.popIn(self.b.reduce)
      }
    }
    go.bezelStyle = .glass
    go.bezelColor = confirming ? .systemRed : .controlAccentColor
    go.isEnabled = !b.cleaning && !selected.isEmpty
  }
  func remove() {
    guard let cleaner, confirming, b.pending == tile, !b.cleaning else { return }
    let files = selected
    b.cleaning = true
    refresh()
    Task {
      failures = await cleaner.remove(files)
      var info = stat()
      if lstat(tile.id, &info) != 0 && errno == ENOENT { b.removed(tile) }
      b.cleaning = false
      if failures.isEmpty { b.finishReview() } else { refresh() }
    }
  }
}
