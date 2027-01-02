import AppKit
import CoreServices

extension Layout {
  mutating func hide(_ ids: Set<String>, catalog: [String: Tile]) {
    hidden.formUnion(ids.intersection(catalog.keys))
    clean(catalog)
  }

  mutating func reveal(_ tile: Tile) {
    guard hidden.remove(tile.id) != nil else { return }
    insert(tile, page: max(0, pages.count - 1))
  }

  // Keep the original reading order, including selections spanning several pages.
  mutating func moveBatch(_ tiles: [Tile], page: Int, index: Int, onto target: Tile?) {
    let ids = Set(tiles.map(\.id))
    guard target?.rule == nil, !tiles.isEmpty, tiles.allSatisfy({ !$0.folder }),
      target.map({ !ids.contains($0.id) }) ?? true
    else { return }
    let preceding =
      pages.indices.contains(page)
      ? pages[page].prefix(index).filter { ids.contains($0.id) }.count : 0
    for p in pages.indices { pages[p].removeAll { ids.contains($0.id) } }
    if let target {
      change(target.id) { t in
        if t.folder {
          t.apps += tiles.map(\.id)
        } else {
          t = Tile(group: tr("Folder"), items: t.apps + tiles.map(\.id))
        }
      }
    } else {
      let slot = max(0, index - preceding)
      let destination = min(page, pages.count)
      let start = min(slot, destination < pages.count ? pages[destination].count : 0)
      for t in tiles.reversed() { insert(t, page: destination, at: start) }
    }
    pages.removeAll { $0.isEmpty }
  }

  // Only combine loose apps. Place each new folder at its first member's position.
  func grouped(by category: (Tile) -> String?) -> Layout {
    var groups = [String: [String]]()
    for t in all where !t.folder {
      if let name = category(t), !name.isEmpty { groups[name, default: []].append(t.id) }
    }
    var folders = [String: Tile]()
    var absorbed = Set<String>()
    for (name, ids) in groups where ids.count > 1 {
      folders[ids[0]] = Tile(group: name, items: ids)
      absorbed.formUnion(ids.dropFirst())
    }
    var result = self
    result.pages = pages.map { page in
      page.compactMap { absorbed.contains($0.id) ? nil : folders[$0.id] ?? $0 }
    }.filter { !$0.isEmpty }
    return result
  }

  static func category(_ tile: Tile) -> String? {
    if let item = MDItemCreate(nil, tile.id as CFString),
      let name = MDItemCopyAttribute(item, "kMDItemAppStoreCategory" as CFString) as? String,
      !name.isEmpty
    {
      return name
    }
    let prefix = "public.app-category."
    guard
      let key = Bundle(path: tile.id)?.object(forInfoDictionaryKey: "LSApplicationCategoryType")
        as? String,
      key.hasPrefix(prefix)
    else { return nil }
    return key.dropFirst(prefix.count).replacingOccurrences(of: "-", with: " ").capitalized
  }

  // A backup describes placement only. Never accept executable paths or app names
  // from the file as authoritative, even if the JSON looks like a saved layout.
  static func restore(_ data: Data, catalog: [String: Tile]) throws -> Layout {
    struct Dimensions: Decodable { let columns, rows: Int }
    let grid = try JSONDecoder().decode(Dimensions.self, from: data)
    guard (4...12).contains(grid.columns), (3...8).contains(grid.rows) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    var result = try JSONDecoder().decode(Layout.self, from: data)
    var visited = result.hidden
    var folders = Set<String>()
    var rules = Set<SmartRule>()
    for page in result.pages + result.parked {
      guard page.count <= result.capacity else { throw CocoaError(.fileReadCorruptFile) }
      for t in page {
        if let rule = t.rule {
          guard t.folder, t.apps.isEmpty, folders.insert(t.id).inserted,
                rules.insert(rule).inserted else { throw CocoaError(.fileReadCorruptFile) }
          continue
        }
        guard t.folder ? (t.apps.count >= 2 && folders.insert(t.id).inserted) : t.apps == [t.id],
          t.apps.allSatisfy({ visited.insert($0).inserted })
        else {
          throw CocoaError(.fileReadCorruptFile)
        }
      }
    }
    guard result.styles.values.allSatisfy({ $0.valid }) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    result.clean(catalog)
    for app in catalog.values.sorted(by: {
      $0.name.localizedStandardCompare($1.name) == .orderedAscending
    })
    where !visited.contains(app.id) {
      result.insert(app, page: max(0, result.pages.count - 1))
    }
    return result
  }
}

extension Board {
  func toggleSelection(_ tile: Tile) {
    guard !tile.folder else { return }
    if !marked.insert(tile.id).inserted { marked.remove(tile.id) }
  }

  func batch(_ tile: Tile) -> [Tile] {
    guard marked.contains(tile.id) else { return [tile] }
    return (normal ? layout.all : items).filter { marked.contains($0.id) }
  }

  func move(_ tile: Tile, page destination: Int, index: Int, onto target: Tile? = nil) {
    guard folder?.rule == nil, target?.rule == nil else { return }
    let tiles = batch(tile)
    update { value in
      if let group {
        let paths = tiles.map(\.id)
        value.change(group) { folder in
          let slot = index + sub * 9
          let removed = folder.apps.prefix(slot).filter { paths.contains($0) }.count
          folder.apps.removeAll { paths.contains($0) }
          folder.apps.insert(
            contentsOf: paths, at: min(folder.apps.count, slot - (paths.count > 1 ? removed : 0)))
        }
      } else if tiles.count > 1 {
        value.moveBatch(tiles, page: destination, index: index, onto: target)
      } else {
        value.move(tile, to: destination, index: index, onto: target)
      }
    }
  }
}
