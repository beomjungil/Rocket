import Combine
import AppKit

struct Tile: Identifiable, Codable, Equatable {
  var id: String
  var name: String
  var apps: [String]
  var rule: SmartRule?
  var folder: Bool { id.hasPrefix("group:") }
  init(_ path: String, _ name: String) {
    id = path
    self.name = name
    apps = [path]
  }
  init(group: String, items: [String]) {
    id = "group:" + UUID().uuidString
    name = group
    apps = items
  }
}
extension String {
  var key: String {
    folding(
      options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current
    ).filter { $0.isLetter || $0.isNumber }
  }
  func score(_ q: String) -> Int {
    if self == q { return 0 }
    if hasPrefix(q) { return 1 }
    if contains(q) { return 2 }
    guard q.count >= 3 else { return 9 }
    let a = Array(prefix(q.count + 1))
    let b = Array(q)
    for i in b.indices {
      var x = b
      x.remove(at: i)
      if a.starts(with: x) { return 4 }
      if i < a.count {
        var y = a
        y.remove(at: i)
        if y.starts(with: b) || y.starts(with: x) { return 4 }
      }
      if i + 1 < b.count {
        var z = b
        z.swapAt(i, i + 1)
        if a.starts(with: z) { return 3 }
      }
    }
    return 9
  }
}
struct Layout: Codable, Equatable {
  var columns: Int = 7
  var rows: Int = 5
  var capacity: Int { columns * rows }
  mutating func resize(_ x: Int, _ y: Int) {
    let ordered = all
    columns = x
    rows = y
    func split(_ tiles: [Tile], capacity: Int) -> [[Tile]] {
      stride(from: 0, to: tiles.count, by: capacity).map {
        Array(tiles[$0..<min($0 + capacity, tiles.count)])
      }
    }
    pages = split(ordered, capacity: capacity)
    parked = parked.flatMap { split($0, capacity: capacity) }
  }
  enum CodingKeys: String, CodingKey {
    case columns, rows, pages, hidden, parked, styles, appearance
  }
  init(pages: [[Tile]] = []) { self.pages = pages }
  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    columns = min(12, max(4, try c.decodeIfPresent(Int.self, forKey: .columns) ?? 7))
    rows = min(8, max(3, try c.decodeIfPresent(Int.self, forKey: .rows) ?? 5))
    parked = try c.decodeIfPresent([[Tile]].self, forKey: .parked) ?? []
    styles = try c.decodeIfPresent([String: TileStyle].self, forKey: .styles) ?? [:]
    appearance = try c.decodeIfPresent(GridAppearance.self, forKey: .appearance) ?? GridAppearance()
    appearance.clamp()
    hidden = try c.decodeIfPresent(Set<String>.self, forKey: .hidden) ?? []
    pages = try c.decode([[Tile]].self, forKey: .pages)
  }
  var parked = [[Tile]]()
  var styles = [String: TileStyle]()
  var appearance = GridAppearance()
  var placements: [Tile] { all + parked.flatMap { $0 } }
  var hidden = Set<String>()
  var pages = [[Tile]]()
  var all: [Tile] { pages.flatMap { $0 } }
  mutating func insert(_ tile: Tile, page: Int, at: Int = .max) {
    let p = min(page, pages.count)
    if p == pages.count { pages.append([]) }
    pages[p].insert(tile, at: min(at, pages[p].count))
    if pages[p].count > capacity {
      let extra = pages[p].removeLast()
      insert(extra, page: p + 1, at: 0)
    }
  }
  mutating func change(_ id: String, _ body: (inout Tile) -> Void) {
    for p in pages.indices {
      if let i = pages[p].firstIndex(where: { $0.id == id }) {
        body(&pages[p][i])
        return
      }
    }
  }
  mutating func reconcile(_ catalog: [String: Tile]) {
    let missing = all.contains { tile in tile.apps.contains { catalog[$0] == nil } }
    clean(catalog)
    if missing { resize(columns, rows) }
  }
  mutating func clean(_ catalog: [String: Tile]) {
    hidden.formIntersection(catalog.keys)
    var seen = hidden
    func filtered(_ list: [[Tile]]) -> [[Tile]] {
      list.map { page in
        page.compactMap { t -> Tile? in
          if t.folder && t.rule != nil { return t }
          var tile = t
          tile.apps = t.apps.filter { catalog[$0] != nil && seen.insert($0).inserted }
          if tile.apps.count < 2 { return tile.apps.first.flatMap { catalog[$0] } }
          return tile
        }
      }.filter { !$0.isEmpty }
    }
    pages = filtered(pages)
    parked = filtered(parked)
    let live = Set(placements.map(\.id))
    styles = styles.filter { catalog[$0.key] != nil || live.contains($0.key) }
  }
  mutating func move(_ source: Tile, to page: Int, index: Int, onto target: Tile? = nil) {
    guard target?.rule == nil, source.id != target?.id, target == nil || !source.folder else {
      return
    }
    for p in pages.indices { pages[p].removeAll { $0.id == source.id } }
    if let target {
      change(target.id) { t in
        if t.folder {
          t.apps += source.apps
        } else {
          t = Tile(group: tr("Folder", "폴더"), items: t.apps + source.apps)
        }
      }
    } else {
      insert(source, page: page, at: index)
    }
    pages.removeAll { $0.isEmpty }
  }
}
@MainActor final class Library: ObservableObject {
  var catalog = [String: Tile]()
  var keys = [String: [String]]()
  @Published var styles = [String: TileStyle]()
  var customIcons = [String: NSImage]()
  @Published var smartItems = [SmartRule: [String]]()
  var smartCategories = [String: String]()
  var recent = [String: Date]()
  var launches = [String: Int]()
  var icons = [String: NSImage]()
  var unseen = Set(UserDefaults.standard.stringArray(forKey: "new") ?? [])
  func icon(_ id: String) -> NSImage {
    if let custom = customIcons[id] { return custom }
    if let cached = icons[id] { return cached }
    let icon = NSWorkspace.shared.icon(forFile: id)
    icon.size = NSSize(width: 128, height: 128)
    icons[id] = icon
    return icon
  }
  // Only Foundation filesystem work goes on the launch worker. Resolve
  // Launch Services, user preferences and the current layout on the main actor.
  nonisolated static let applicationPaths = [
    "/System/Applications", "/Applications", NSHomeDirectory() + "/Applications",
  ]
  nonisolated static func discover(paths: [String] = applicationPaths) -> [Tile] {
    let fm = FileManager.default
    var apps = [Tile]()
    func visit(_ url: URL, depth: Int) {
      let urls =
        (try? fm.contentsOfDirectory(
          at: url, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
          options: .skipsHiddenFiles)) ?? []
      for u in urls {
        if u.pathExtension == "app" {
          guard !["Rocket.app", "Drawer.app", "Orbit.app"].contains(u.lastPathComponent),
            u.path != Bundle.main.bundlePath,
            fm.isExecutableFile(atPath: Bundle(url: u)?.executablePath ?? "")
          else { continue }
          let name = fm.displayName(atPath: u.path).replacingOccurrences(of: ".app", with: "")
          apps.append(Tile(u.path, name))
        } else if depth > 0,
          let values = try? u.resourceValues(forKeys: [
            .isDirectoryKey, .isPackageKey, .isSymbolicLinkKey,
          ]), values.isDirectory == true, values.isPackage != true, values.isSymbolicLink != true
        {
          visit(u, depth: depth - 1)
        }
      }
    }
    for path in paths {
      visit(URL(fileURLWithPath: path), depth: 2)
    }
    return apps
  }

  func scan(storage: UserDefaults = .standard, discovered: [Tile]? = nil) -> Layout {
    var apps = discovered ?? Self.discover()
    if let safari = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Safari"),
      !apps.contains(where: { $0.id.hasSuffix("/Safari.app") })
    {
      apps.append(Tile(safari.path, "Safari"))
    }
    apps.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    catalog = Dictionary(apps.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    unseen.formIntersection(catalog.keys)
    icons = icons.filter { catalog[$0.key] != nil }
    keys = catalog.mapValues { app in
      let base = URL(fileURLWithPath: app.id).deletingPathExtension().lastPathComponent
      return [app.name.key, base.key, (koreanNames[base] ?? "").key].filter { !$0.isEmpty }
    }
    let saved = storage.data(forKey: "layout").flatMap {
      try? JSONDecoder().decode(Layout.self, from: $0)
    }
    recent = storage.dictionary(forKey: "recentInstalls") as? [String: Date] ?? [:]
    launches = storage.dictionary(forKey: "launchCounts") as? [String: Int] ?? [:]
    launches = launches.filter { catalog[$0.key] != nil }
    let cutoff = Date().addingTimeInterval(-7 * 86400)
    recent = recent.filter { catalog[$0.key] != nil && $0.value >= cutoff }
    if storage.object(forKey: "recentInstalls") == nil {
      for app in apps where !app.id.hasPrefix("/System/") {
        let url = URL(fileURLWithPath: app.id)
        if let date = try? url.resourceValues(forKeys: [.addedToDirectoryDateKey])
          .addedToDirectoryDate,
          date >= cutoff
        {
          recent[app.id] = date
        }
      }
    }
    smartCategories = smartCategories.filter { catalog[$0.key] != nil }
    var layout = saved ?? Layout()
    layout.reconcile(catalog)
    var used = layout.hidden.union(layout.placements.flatMap(\.apps))
    func append(_ t: Tile) {
      layout.insert(t, page: max(0, layout.pages.count - 1))
      used.formUnion(t.apps)
    }
    if saved == nil {
      let first =
        "Safari|Mail|Messages|FaceTime|Maps|Photos|Calendar|Contacts|Reminders|Notes|Freeform|Music|TV|Podcasts|App Store|Weather|Clock|Calculator|Books|Home|FindMy|System Settings|Passwords|Shortcuts|Preview|QuickTime Player|iPhone Mirroring|Utilities|ChatGPT|Craft|Figma|KakaoTalk|Google Chrome|Ghostty|Xcode"
      for base in first.components(separatedBy: "|") {
        if base == "Utilities" {
          let paths = apps.filter { $0.id.hasPrefix("/System/Applications/Utilities/") }.map(\.id)
          if paths.count > 1 { append(Tile(group: tr("Utilities", "유틸리티"), items: paths)) }
        } else if let app = apps.first(where: { $0.id.hasSuffix("/" + base + ".app") }) {
          append(app)
        }
      }
    }
    for app in apps where !used.contains(app.id) {
      if saved != nil {
        unseen.insert(app.id)
        let url = URL(fileURLWithPath: app.id)
        recent[app.id] =
          (try? url.resourceValues(forKeys: [.addedToDirectoryDateKey]).addedToDirectoryDate)
          ?? Date()
      }
      append(app)
    }
    configure(layout)
    return layout
  }
  func search(_ query: String, excluding hidden: Set<String> = []) -> [Tile] {
    let q = query.key
    let alt = query.latinKeys.key
    if q.isEmpty {
      return catalog.values.filter { !hidden.contains($0.id) && $0.name.contains(query) }.sorted {
        $0.name < $1.name
      }
    }
    let initials = query.isInitialQuery ? query.initials : ""
    return catalog.values.compactMap { tile -> (Tile, Int)? in
      guard !hidden.contains(tile.id) else { return nil }
      let style = styles[tile.id]
      let names =
        (keys[tile.id] ?? [tile.name.key]) + [style?.name?.key].compactMap { $0 }
        + (style?.aliases ?? []).map(\.key)
      let s =
        names.map { name in
          min(
            name.score(q), alt == q ? 9 : name.score(alt),
            !initials.isEmpty && name.initials.contains(initials) ? 2 : 9)
        }.min() ?? 9
      return s < 9 ? (tile, s) : nil
    }.sorted {
      $0.1 == $1.1
        ? $0.0.name.localizedStandardCompare($1.0.name) == .orderedAscending : $0.1 < $1.1
    }.map { $0.0 }
  }
}
