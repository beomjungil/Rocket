import ImageIO
import AppKit
import UniformTypeIdentifiers

struct GridAppearance: Codable, Equatable {
  var scale = 1.0
  var spacing = 1.0
  var blur = 1.0
  mutating func clamp() {
    scale = min(1.25, max(0.6, scale))
    spacing = min(1.1, max(0.78, spacing))
    blur = min(1, max(0, blur))
  }
}

struct TileStyle: Codable, Equatable {
  var name: String?
  var aliases: [String] = []
  var png: Data?
  var tint: Int = 0
  static let colors: [NSColor] = [
    .clear, .red, .orange, .yellow, .green, .systemTeal, .blue, .systemIndigo, .purple, .systemPink,
  ]
  var valid: Bool {
    Self.colors.indices.contains(tint)
      && (name?.count ?? 0) <= 64 && aliases.count <= 24 && aliases.allSatisfy { $0.count <= 64 }
      && (png.map { $0.count <= 163840 && $0.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]) }
        ?? true)
  }
  static func thumbnail(_ source: CGImageSource) -> NSImage? {
    let opts =
      [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: 192,
      ] as CFDictionary
    guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, opts) else { return nil }
    return NSImage(cgImage: image, size: .zero)
  }
  var image: NSImage? {
    guard valid, let png, let source = CGImageSourceCreateWithData(png as CFData, nil) else {
      return nil
    }
    return Self.thumbnail(source)
  }
  static func load(_ url: URL) -> Data? {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let preview = thumbnail(source), let data = preview.tiffRepresentation,
      let rep = NSBitmapImageRep(data: data),
      let png = rep.representation(using: .png, properties: [:]), png.count <= 163840
    else { return nil }
    return png
  }
}

extension String {
  private static let consonants = Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ")
  var isInitialQuery: Bool {
    !isEmpty && allSatisfy { Self.consonants.contains($0) || $0.isWhitespace }
  }
  var initials: String {
    var result = ""
    for scalar in unicodeScalars {
      let n = Int(scalar.value)
      if (0xAC00...0xD7A3).contains(n) {
        result.append(Self.consonants[(n - 0xAC00) / 588])
      } else if (0x1100...0x1112).contains(n) {
        result.append(Self.consonants[n - 0x1100])
      } else if Self.consonants.contains(Character(scalar)) {
        result.unicodeScalars.append(scalar)
      }
    }
    return result
  }
}

enum SmartRule: String, Codable, CaseIterable {
  case recent, frequent, development, games
  var title: String {
    switch self {
    case .recent: tr("Recently Added", "최근 추가된 앱")
    case .frequent: tr("Most Used", "자주 사용하는 앱")
    case .development: tr("Development", "개발")
    case .games: tr("Games", "게임")
    }
  }
  var symbol: String {
    switch self {
    case .recent: "clock.fill"
    case .frequent: "star.fill"
    case .development: "hammer.fill"
    case .games: "gamecontroller.fill"
    }
  }
}

extension Layout {
  mutating func park(_ index: Int) {
    guard pages.count > 1, pages.indices.contains(index) else { return }
    parked.append(pages.remove(at: index))
  }
  mutating func unpark(_ index: Int) {
    guard parked.indices.contains(index) else { return }
    pages.append(parked.remove(at: index))
  }
  mutating func deletePage(_ index: Int, parked hiddenPage: Bool) {
    let tiles: [Tile]
    if hiddenPage {
      guard parked.indices.contains(index) else { return }
      tiles = parked.remove(at: index)
    } else {
      guard pages.indices.contains(index), pages.count > 1 else { return }
      tiles = pages.remove(at: index)
    }
    hidden.formUnion(tiles.flatMap(\.apps))
    for tile in tiles where tile.folder { styles[tile.id] = nil }
  }
  mutating func setSmart(_ rule: SmartRule, enabled: Bool, page: Int) {
    if enabled {
      guard !placements.contains(where: { $0.rule == rule }) else { return }
      var tile = Tile(group: rule.title, items: [])
      tile.rule = rule
      insert(tile, page: page, at: 0)
    } else {
      for tile in placements where tile.rule == rule { styles[tile.id] = nil }
      pages = pages.map { $0.filter { $0.rule != rule } }.filter { !$0.isEmpty }
      parked = parked.map { $0.filter { $0.rule != rule } }.filter { !$0.isEmpty }
    }
  }
}

extension Library {
  func members(_ tile: Tile) -> [String] {
    if let rule = tile.rule { return smartItems[rule] ?? [] }
    return tile.apps
  }
  func title(_ tile: Tile) -> String { styles[tile.id]?.name ?? tile.name }
  func configure(_ layout: Layout, now: Date = Date()) {
    if styles != layout.styles {
      for id in customIcons.keys where layout.styles[id]?.png == nil { customIcons[id] = nil }
      for (id, style) in layout.styles where style.png != styles[id]?.png {
        customIcons[id] = style.image
      }
      styles = layout.styles
    }
    let rules = Set(layout.all.compactMap(\.rule))
    var result = [SmartRule: [String]]()
    defer { if result != smartItems { smartItems = result } }
    guard !rules.isEmpty else { return }
    let visible = Set(layout.all.flatMap(\.apps)).intersection(catalog.keys)
    let ids = visible.sorted { (catalog[$0]?.name ?? "", $0) < (catalog[$1]?.name ?? "", $1) }
    if rules.contains(.recent) {
      let cutoff = now.addingTimeInterval(-7 * 86400)
      result[.recent] = ids.filter { (recent[$0] ?? .distantPast) >= cutoff }
        .sorted { recent[$0]! > recent[$1]! }
    }
    if rules.contains(.frequent) {
      result[.frequent] = Array(
        ids.filter { launches[$0, default: 0] > 0 }
          .sorted { launches[$0, default: 0] > launches[$1, default: 0] }.prefix(18))
    }
    if rules.contains(.development) || rules.contains(.games) {
      for id in ids {
        if smartCategories[id] == nil {
          smartCategories[id] =
            Bundle(path: id)?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String
            ?? ""
        }
        let tag = smartCategories[id] ?? ""
        if tag == "public.app-category.developer-tools" {
          result[.development, default: []].append(id)
        }
        if tag.hasSuffix("-games") || tag == "public.app-category.games" {
          result[.games, default: []].append(id)
        }
      }
    }
  }
}
