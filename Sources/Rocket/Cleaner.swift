import SwiftUI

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
        errors.append(item.id + tr(" changed or unavailable", " 변경되었거나 접근할 수 없음"))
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

struct Review: View {
  @ObservedObject var b: Board
  let tile: Tile
  @State private var items = [RemovalItem]()
  @State private var chosen = Set<String>()
  @State private var loading = true
  @State private var confirming = false
  @State private var failures = [String]()
  @State private var cleaner: Cleaner?
  var selected: [RemovalItem] { items.filter { chosen.contains($0.id) } }
  var body: some View {
    VStack(alignment: .leading, spacing: 15) {
      HStack(spacing: 14) {
        Icon(tile: tile, side: 64, lib: b.library)
        VStack(alignment: .leading, spacing: 4) {
          Text(tile.name).font(.title2.bold())
          if loading {
            Text(tr("Finding related files…", "관련 파일을 찾고 있습니다…"))
          } else {
            Text(
              "\(selected.count) / \(items.count)  ·  "
                + ByteCountFormatter.string(
                  fromByteCount: selected.compactMap(\.bytes).reduce(0, +), countStyle: .file)
            ).foregroundStyle(.secondary)
          }
        }
        Spacer()
        if loading || b.cleaning { ProgressView().controlSize(.small) }
      }
      if !failures.isEmpty {
        ScrollView { Text(failures.joined(separator: "\n")).textSelection(.enabled) }.frame(
          maxHeight: 200)
      } else if !loading {
        Text(
          confirming
            ? tr(
              "Move these items to the Trash? App data may be lost.",
              "선택한 항목을 휴지통으로 이동할까요? 앱에 저장한 데이터도 삭제될 수 있습니다.")
            : tr(
              "Review the selected items. Shared folders and documents are excluded.",
              "선택한 항목을 확인하세요. 공유 폴더와 문서는 제외됩니다.")
        ).fixedSize(horizontal: false, vertical: true)
        ScrollView {
          VStack(spacing: 0) {
            ForEach(confirming ? selected : items) { item in
              HStack(spacing: 12) {
                Toggle(
                  "",
                  isOn: Binding(
                    get: { chosen.contains(item.id) },
                    set: { state in
                      if state { chosen.insert(item.id) } else { chosen.remove(item.id) }
                    })
                ).toggleStyle(.checkbox).labelsHidden().disabled(item.id == tile.id || confirming)
                VStack(alignment: .leading, spacing: 3) {
                  Text(item.kind).font(.headline)
                  Text((item.id as NSString).abbreviatingWithTildeInPath).font(.caption)
                    .foregroundStyle(.secondary).lineLimit(2).truncationMode(.middle).help(item.id)
                }
                Spacer()
                Text(item.size).monospacedDigit()
              }.padding(12)
              Divider()
            }
          }
        }.frame(height: min(310, CGFloat(confirming ? selected.count : items.count) * 67))
          .background(.black.opacity(0.18), in: .rect(cornerRadius: 12))
      }
      HStack {
        if !confirming && failures.isEmpty && !loading {
          Button(tr("Select All", "모두 선택")) { chosen = Set(items.map(\.id)) }
        }
        Spacer()
        Button(failures.isEmpty ? tr("Cancel", "취소") : tr("Close", "닫기")) { b.finishReview() }
        if failures.isEmpty {
          if confirming {
            Button(tr("Move to Trash", "휴지통으로 이동"), role: .destructive) { remove() }
              .buttonStyle(.glass)
              .foregroundStyle(.white)
              .background(Color(red: 0.85, green: 0.11, blue: 0.14), in: .rect(cornerRadius: 6))
              .disabled(loading || selected.isEmpty)
          } else {
            Button(tr("Review…", "선택 항목 검토…")) { confirming = true }
              .disabled(loading || selected.isEmpty)
          }
        }
      }.buttonStyle(.glass).disabled(b.cleaning)
    }.padding(24).frame(width: 560).glassEffect(
      .regular.tint(.black.opacity(0.36)), in: .rect(cornerRadius: 28)
    )
    .animation(b.reduce ? nil : .easeInOut(duration: 0.2), value: loading)
    .animation(b.reduce ? nil : .easeInOut(duration: 0.2), value: confirming)
    .task {
      let url = URL(fileURLWithPath: tile.id)
      let paths = Array(b.library.catalog.keys)
      let scan = Task.detached(priority: .userInitiated) {
        let id = Bundle(url: url)?.bundleIdentifier
        let duplicate = paths.contains {
          $0 != url.path && Bundle(path: $0)?.bundleIdentifier == id
        }
        let worker = Cleaner(app: url, multipleCopies: duplicate)
        return (worker, worker.scan())
      }
      let (worker, found) = await withTaskCancellationHandler(
        operation: { await scan.value }, onCancel: { scan.cancel() })
      guard !Task.isCancelled else { return }
      cleaner = worker
      items = found
      chosen = Set(found.filter(\.selected).map(\.id))
      if found.isEmpty {
        failures = [tr("The app is unavailable or protected.", "앱에 접근할 수 없거나 보호되어 있습니다.")]
      }
      #if DEBUG
        if CommandLine.arguments.contains("--verify-workflow") { confirming = true }
      #endif
      loading = false
    }
  }
  func remove() {
    guard let cleaner, !b.cleaning else { return }
    let files = selected
    b.cleaning = true
    Task { @MainActor in
      failures = await cleaner.remove(files)
      var info = stat()
      if lstat(tile.id, &info) != 0 && errno == ENOENT { b.removed(tile) }
      b.cleaning = false
      if failures.isEmpty { b.finishReview() }
    }
  }
}
