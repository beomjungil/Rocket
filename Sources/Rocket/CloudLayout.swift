import CryptoKit
import SwiftUI

// No absolute paths or user names travel between Macs. Bundle identifiers take
// precedence, and duplicate installations are disambiguated by their file names.
struct CloudDocument: Codable {
  struct App: Codable, Equatable {
    let bundle: String?
    let file: String
    init(_ path: String) {
      bundle = Bundle(path: path)?.bundleIdentifier
      file = URL(fileURLWithPath: path).lastPathComponent
    }
  }

  var version = 1
  var revision = UUID()
  var apps: [String: App]
  var layout: Layout

  static func translate(_ source: Layout, _ paths: [String: String]) -> Layout {
    var copy = source
    func mapID(_ id: String) -> String { paths[id] ?? id }
    func page(_ tiles: [Tile]) -> [Tile] {
      tiles.map { item in
        var tile = item
        tile.id = mapID(item.id)
        tile.apps = item.apps.map(mapID)
        return tile
      }
    }
    copy.pages = source.pages.map(page)
    copy.parked = source.parked.map(page)
    copy.hidden = Set(source.hidden.map(mapID))
    copy.styles = Dictionary(
      source.styles.map { (mapID($0.key), $0.value) },
      uniquingKeysWith: { a, _ in a })
    return copy
  }

  init(_ local: Layout, catalog: [String: App], previous: CloudDocument? = nil) throws {
    let paths = try previous?.matches(catalog) ?? [:]
    var inverse = Dictionary(uniqueKeysWithValues: paths.map { ($0.value, $0.key) })
    apps = [:]
    for (path, app) in catalog {
      let id = inverse[path] ?? UUID().uuidString
      inverse[path] = id
      apps[id] = app
    }
    layout = Self.translate(local, inverse)
    // Keep apps that only exist on the other Mac across a local edit.
    if let old = previous {
      for (id, app) in old.apps where paths[id] == nil {
        apps[id] = app
        if old.layout.hidden.contains(id) { layout.hidden.insert(id) }
        layout.styles[id] = old.layout.styles[id]
      }
      for hidden in [false, true] {
        let pages = hidden ? old.layout.parked : old.layout.pages
        for (p, page) in pages.enumerated() {
          for (index, tile) in page.enumerated() {
            let missing = tile.apps.filter { paths[$0] == nil }
            guard !missing.isEmpty else { continue }
            var restored = tile
            if tile.folder {
              let known = tile.apps.filter { paths[$0] != nil }
              if known.count == 1, let key = known.first {
                // A two-app folder can collapse to one tile on import.
                restored.apps = tile.apps
                if Self.merge(&layout.pages, key, restored)
                  || Self.merge(&layout.parked, key, restored)
                {
                  layout.styles[tile.id] = old.layout.styles[tile.id]
                  continue
                }
              }
              restored.apps = missing
              if Self.merge(&layout.pages, tile.id, restored, order: tile.apps)
                || Self.merge(&layout.parked, tile.id, restored, order: tile.apps)
              {
                continue
              }
              if missing.count == 1 {
                restored = Tile(missing[0], old.apps[missing[0]]?.file ?? "")
              } else {
                layout.styles[tile.id] = old.layout.styles[tile.id]
              }
            }
            if hidden {
              var parked = Layout(pages: layout.parked)
              parked.columns = layout.columns
              parked.rows = layout.rows
              parked.insert(restored, page: p, at: index)
              layout.parked = parked.pages
            } else {
              layout.insert(restored, page: p, at: index)
            }
          }
        }
      }
    }
    try validate()
  }

  private static func merge(
    _ pages: inout [[Tile]], _ key: String, _ tile: Tile, order: [String] = []
  ) -> Bool {
    for p in pages.indices {
      if let i = pages[p].firstIndex(where: { $0.id == key }) {
        if key == tile.id {
          for id in tile.apps {
            let slot = order.firstIndex(of: id) ?? pages[p][i].apps.count
            pages[p][i].apps.insert(id, at: min(slot, pages[p][i].apps.count))
          }
        } else {
          pages[p][i] = tile
        }
        return true
      }
    }
    return false
  }

  func validate() throws {
    let tiles = (layout.pages + layout.parked).flatMap { $0 }
    let refs = tiles.flatMap(\.apps) + Array(layout.hidden)
    let groups = Set(tiles.filter(\.folder).map(\.id))
    guard version == 1, !apps.isEmpty, apps.count <= 10000,
      apps.keys.allSatisfy({ UUID(uuidString: $0) != nil }),
      refs.count == apps.count, Set(refs) == Set(apps.keys),
      layout.styles.keys.allSatisfy({ apps[$0] != nil || groups.contains($0) }),
      tiles.allSatisfy({ $0.folder || $0.apps == [$0.id] })
    else { throw CocoaError(.fileReadCorruptFile) }
  }

  func matches(_ catalog: [String: App]) throws -> [String: String] {
    let bundles = Dictionary(grouping: catalog.keys, by: { catalog[$0]?.bundle })
    let files = Dictionary(grouping: catalog.keys, by: { catalog[$0]?.file })
    var found = [String: String]()
    var used = Set<String>()
    for id in apps.keys.sorted() {
      guard let app = apps[id] else { continue }
      var candidates = app.bundle == nil ? files[app.file] ?? [] : bundles[app.bundle] ?? []
      if candidates.count > 1 { candidates = candidates.filter { catalog[$0]?.file == app.file } }
      guard !candidates.isEmpty else { continue }
      // Never silently remap two copies to the same installation.
      guard candidates.count == 1, let path = candidates.first, used.insert(path).inserted else {
        throw CocoaError(.fileReadCorruptFile)
      }
      found[id] = path
    }
    return found
  }

  func imported(_ catalog: [String: Tile], identities: [String: App]) throws -> Layout {
    try validate()
    let paths = try matches(identities)
    guard !paths.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
    let local = Self.translate(layout, paths)
    return try Layout.restore(JSONEncoder().encode(local), catalog: catalog)
  }

  static func fingerprint(_ layout: Layout) throws -> Data {
    var copy = layout
    copy.hidden = []
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    return Data(
      SHA256.hash(data: try encoder.encode(copy) + encoder.encode(layout.hidden.sorted())))
  }
}

enum CloudFile {
  static let limit = 32 * 1024 * 1024
  static func read(_ url: URL) throws -> CloudDocument? {
    let fm = FileManager.default
    let siblings = try fm.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)
    guard siblings.contains(url.lastPathComponent) else {
      if siblings.contains(".\(url.lastPathComponent).icloud") {
        try fm.startDownloadingUbiquitousItem(at: url)
        throw CocoaError(.fileReadUnknown)
      }
      return nil
    }
    let info = try url.resourceValues(forKeys: [
      .isRegularFileKey, .isSymbolicLinkKey,
      .ubiquitousItemDownloadingStatusKey, .ubiquitousItemHasUnresolvedConflictsKey,
    ])
    if let status = info.ubiquitousItemDownloadingStatus, status != .current {
      try fm.startDownloadingUbiquitousItem(at: url)
      throw CocoaError(.fileReadUnknown)
    }
    guard info.isRegularFile == true, info.isSymbolicLink != true,
      info.ubiquitousItemHasUnresolvedConflicts != true,
      NSFileVersion.unresolvedConflictVersionsOfItem(at: url)?.isEmpty != false
    else { throw CocoaError(.fileReadUnknown) }
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    guard let data = try handle.read(upToCount: limit + 1), data.count <= limit else {
      throw CocoaError(.fileReadCorruptFile)
    }
    let doc = try JSONDecoder().decode(CloudDocument.self, from: data)
    try doc.validate()
    return doc
  }

  static func transact(_ file: URL, _ transform: (CloudDocument?) throws -> CloudDocument?) throws {
    var error: NSError?
    var outcome: Result<Void, Error>?
    NSFileCoordinator().coordinate(writingItemAt: file, options: [], error: &error) { url in
      outcome = Result {
        let old = try read(url)
        guard let next = try transform(old) else { return }
        try next.validate()
        let data = try JSONEncoder().encode(next)
        guard data.count <= limit else { throw CocoaError(.fileWriteOutOfSpace) }
        try data.write(to: url, options: old == nil ? .withoutOverwriting : .atomic)
      }
    }
    if let error { throw error }
    guard let outcome else { throw CocoaError(.fileReadUnknown) }
    try outcome.get()
  }
}

enum CloudDecision {
  case pull, push, conflict, unchanged
  static func resolve(
    localChanged: Bool, remoteChanged: Bool, identical: Bool,
    choice: CloudLayout.Choice?
  ) -> Self {
    if identical || choice == .remote { return .pull }
    if choice == .local { return .push }
    if remoteChanged { return localChanged ? .conflict : .pull }
    return localChanged ? .push : .unchanged
  }
}

@MainActor final class CloudLayout: ObservableObject {
  private struct Anchor: Codable {
    var bookmark: Data
    var revision: UUID?
    var fingerprint: Data?
  }
  private let storage: UserDefaults
  private let key = "cloudLayout.anchor"
  private var anchor: Anchor?
  private var debounce: Task<Void, Never>?
  private var applying = false
  private var repeatSync = false
  @Published private(set) var connected = false
  @Published private(set) var busy = false
  @Published private(set) var failure = false
  @Published private(set) var conflict: UUID?
  @Published private(set) var checked = false
  enum Choice { case local, remote }

  init(storage: UserDefaults) {
    self.storage = storage
    if storage === UserDefaults.standard, let data = storage.data(forKey: key) {
      anchor = try? JSONDecoder().decode(Anchor.self, from: data)
      connected = anchor != nil
    }
  }

  func choose(_ board: Board) {
    guard let window = NSApp.keyWindow, storage === UserDefaults.standard else { return }
    let panel = NSOpenPanel()
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.canCreateDirectories = true
    panel.message = tr(
      "Choose the same private iCloud Drive folder on each Mac to sync your layout and custom icons."
    )
    panel.beginSheetModal(for: window) { [weak self] response in
      guard let self, response == .OK, let url = panel.url else { return }
      do {
        guard FileManager.default.isUbiquitousItem(at: url) else {
          throw CocoaError(.fileReadUnknown)
        }
        anchor = Anchor(bookmark: try url.bookmarkData())
        connected = true
        start(board)
      } catch { failure = true }
    }
  }

  func disconnect() {
    guard !busy else { return }
    debounce?.cancel()
    storage.removeObject(forKey: key)
    anchor = nil
    connected = false
    checked = false
    failure = false
    conflict = nil
  }

  func changed(_ board: Board) {
    guard connected, !applying else { return }
    debounce?.cancel()
    debounce = Task { [weak self, weak board] in
      try? await Task.sleep(for: .seconds(1))
      guard !Task.isCancelled, let board else { return }
      self?.start(board)
    }
  }

  func start(_ board: Board, choice: Choice? = nil) {
    guard var base = anchor, !board.library.catalog.isEmpty else { return }
    guard !busy else {
      repeatSync = true
      return
    }
    debounce?.cancel()
    busy = true
    let snapshot = board.layout
    let catalog = board.library.catalog
    let expected = conflict
    Task {
      defer {
        busy = false
        if repeatSync {
          repeatSync = false
          changed(board)
        }
      }
      do {
        let result = try await Task.detached(priority: .utility) { [base] in
          var stale = false
          let folder = try URL(
            resolvingBookmarkData: base.bookmark, options: [.withoutUI, .withoutMounting],
            relativeTo: nil, bookmarkDataIsStale: &stale)
          guard !stale, FileManager.default.isUbiquitousItem(at: folder) else {
            throw CocoaError(.fileReadUnknown)
          }
          let file = folder.appendingPathComponent("Rocket Layout.json")
          let identities = Dictionary(
            uniqueKeysWithValues: catalog.keys.map { ($0, CloudDocument.App($0)) })
          let fingerprint = try CloudDocument.fingerprint(snapshot)
          var revision = base.revision
          var incoming: Layout?
          var conflictID: UUID?
          try CloudFile.transact(file) { doc in
            if let doc {
              let imported = try doc.imported(catalog, identities: identities)
              let choice = doc.revision == expected ? choice : nil
              switch CloudDecision.resolve(
                localChanged: base.fingerprint != fingerprint,
                remoteChanged: doc.revision != base.revision, identical: imported == snapshot,
                choice: choice)
              {
              case .pull:
                revision = doc.revision
                incoming = imported
                return nil
              case .conflict:
                conflictID = doc.revision
                return nil
              case .unchanged: return nil
              case .push: break
              }
            } else if base.revision != nil || expected != nil {
              // Never recreate an externally removed document silently.
              throw CocoaError(.fileNoSuchFile)
            }
            let next = try CloudDocument(snapshot, catalog: identities, previous: doc)
            revision = next.revision
            return next
          }
          return (
            revision, incoming, conflictID, try CloudDocument.fingerprint(incoming ?? snapshot)
          )
        }.value
        failure = false
        conflict = result.2
        checked = true
        guard conflict == nil else {
          storage.set(try JSONEncoder().encode(base), forKey: key)
          return
        }
        if let incoming = result.1, incoming != snapshot {
          guard board.layout == snapshot, board.library.catalog == catalog,
            !board.organizing, !board.cleaning, board.pending == nil, board.drag == nil,
            board.group == nil, board.customizing == nil, !board.editing, board.query.isEmpty,
            !board.overview
          else {
            // Defer until the next save or open instead of polling during interaction.
            checked = false
            return
          }
          applying = true
          board.update { $0 = incoming }
          applying = false
        }
        base.revision = result.0
        base.fingerprint = result.3
        anchor = base
        storage.set(try JSONEncoder().encode(base), forKey: key)
      } catch { failure = true }
    }
  }
}

struct CloudSettings: View {
  let b: Board
  @ObservedObject var cloud: CloudLayout
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      if cloud.failure {
        Text(tr("Sync paused. Check the folder and resolve any iCloud Drive file conflicts."))
          .font(.caption).foregroundStyle(.orange)
      }
      if !cloud.connected {
        HStack(spacing:16) {
        Text(
          tr(
            "Choose the same private iCloud Drive folder on each Mac to sync your layout and custom icons."
          )
        )
        .font(.caption).foregroundStyle(.secondary)
        .fixedSize(horizontal:false,vertical:true)
        Spacer(minLength:0)
        Button(tr("Choose Folder…")) { cloud.choose(b) }.fixedSize()
        }
      } else {
        if cloud.conflict != nil && !cloud.failure {
          Text(tr("Layouts differ. Choose which one to keep."))
          HStack {
            Button(tr("Use This Mac")) { cloud.start(b, choice: .local) }
            Button(tr("Use iCloud Drive")) { cloud.start(b, choice: .remote) }
          }
        } else if cloud.checked && !cloud.failure && !cloud.busy {
          Text(tr("Layout saved in the selected folder.")).font(.caption).foregroundStyle(
            .secondary)
        }
        HStack {
          Button(tr("Sync Now")) { cloud.start(b) }
          Button(tr("Disconnect")) { cloud.disconnect() }
          if cloud.busy { ProgressView().controlSize(.small) }
        }
      }
    }.frame(maxWidth: .infinity, alignment: .leading).disabled(cloud.busy)
  }
}
