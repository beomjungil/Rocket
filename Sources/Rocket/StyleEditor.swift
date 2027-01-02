import AppKit
import UniformTypeIdentifiers

@MainActor final class StyleEditor: Surface {
  let b: Board, tile: Tile
  var style: TileStyle
  let name = NSTextField(), aliases = NSTextField()
  let preview = Surface()
  init(_ board: Board, _ tile: Tile) {
    self.b = board
    self.tile = tile
    style = board.layout.styles[tile.id] ?? TileStyle()
    super.init(frame: .zero)
    name.stringValue = style.name ?? ""
    name.placeholderString = tile.name
    aliases.stringValue = style.aliases.joined(separator: ", ")
    aliases.placeholderString = "Mail, Email, Inbox"
  }
  required init?(coder: NSCoder) { fatalError() }
  var lastSize = CGSize.zero
  override func layout() {
    super.layout()
    guard lastSize != bounds.size, bounds.height > 180 else { return }
    lastSize = bounds.size
    let w = bounds.width
    put(preview, CGRect(x: w / 2 - 50, y: 20, width: 100, height: 100))
    showPreview()
    if tile.folder {
      for (i, color) in TileStyle.colors.enumerated() {
        let v = button(
          i == 0 ? "×" : "", CGRect(x: w / 2 - 170 + CGFloat(i) * 34, y: 130, width: 29, height: 29)
        ) { [weak self] in
          self?.style.tint = i
          self?.showPreview()
        }
        v.isBordered = false
        v.wantsLayer = true
        v.layer?.cornerRadius = 14
        v.layer?.backgroundColor = color.cgColor
        v.setAccessibilityLabel("\(i+1)")
      }
    } else {
      button(tr("Choose Image…"), CGRect(x: w / 2 - 100, y: 128, width: 200, height: 32)) {
        [weak self] in self?.choose()
      }
      label(
        tr("Display Name"), CGRect(x: 32, y: 176, width: w - 64, height: 22), 14, .semibold,
        .natural)
      put(name, CGRect(x: 32, y: 201, width: w - 64, height: 30))
      label(
        tr("Search Aliases"), CGRect(x: 32, y: 248, width: w - 64, height: 22), 14, .semibold,
        .natural)
      put(aliases, CGRect(x: 32, y: 273, width: w - 64, height: 30))
    }
    let y = bounds.height - 60
    button(tr("Reset"), CGRect(x: 25, y: y, width: 114, height: 34)) { [weak self] in
      self?.style = TileStyle()
      self?.name.stringValue = ""
      self?.aliases.stringValue = ""
      self?.showPreview()
    }
    button(tr("Cancel"), CGRect(x: w - 265, y: y, width: 112, height: 34)) { [b] in
      b.customizing = nil
    }
    button(tr("Done"), CGRect(x: w - 143, y: y, width: 116, height: 34)) { [weak self] in
      self?.save()
    }.keyEquivalent = "\r"
  }
  func showPreview() {
    preview.clearViews()
    if tile.folder {
      let art = preview.put(Artwork(tile, b.library), preview.bounds)
      art.plate.tintColor =
        style.tint == 0 ? nil : TileStyle.colors[style.tint].withAlphaComponent(0.42)
    } else {
      let image = style.image ?? NSWorkspace.shared.icon(forFile: tile.id)
      preview.put(NSImageView(image: image), preview.bounds).imageScaling =
        .scaleProportionallyUpOrDown
    }
  }
  func choose() {
    guard let window else { return }
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image]
    panel.beginSheetModal(for: window) { [weak self] result in
      guard result == .OK, let url = panel.url, let self else { return }
      if let png = TileStyle.load(url) {
        self.style.png = png
        self.showPreview()
      } else {
        let alert = NSAlert()
        alert.messageText = tr("Unable to load image")
        alert.beginSheetModal(for: window)
      }
    }
  }
  func save() {
    let value = name.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    style.name = value.isEmpty || value == tile.name ? nil : String(value.prefix(64))
    style.aliases = Array(
      aliases.stringValue.split(whereSeparator: { ",，、".contains($0) }).map {
        String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(64))
      }.filter { !$0.isEmpty }.prefix(24))
    b.update { $0.styles[tile.id] = style == TileStyle() ? nil : style }
    b.customizing = nil
  }
}
