import SwiftUI
import UniformTypeIdentifiers

struct StyleEditor: View {
  @ObservedObject var b: Board
  let tile: Tile
  @State private var style: TileStyle
  @State private var name: String
  @State private var aliases: String
  @State private var failed = false

  init(b: Board, tile: Tile) {
    self.b = b
    self.tile = tile
    let current = b.layout.styles[tile.id] ?? TileStyle()
    _style = State(initialValue: current)
    _name = State(initialValue: current.name ?? "")
    _aliases = State(initialValue: current.aliases.joined(separator: ", "))
  }

  var body: some View {
    VStack(spacing: 18) {
      if tile.folder {
        Icon(tile: tile, side: 96, lib: b.library, previewTint: style.tint)
        HStack(spacing: 9) {
          ForEach(TileStyle.colors.indices, id: \.self) { i in
            Button {
              withAnimation(.easeInOut(duration: 0.16)) { style.tint = i }
            } label: {
              Circle().fill(i == 0 ? .white.opacity(0.18) : TileStyle.colors[i])
                .frame(width: 25, height: 25).overlay {
                  if i == 0 { Image(systemName: "slash.circle") }
                  if style.tint == i { Circle().stroke(.white, lineWidth: 2).padding(-3) }
                }
            }.accessibilityLabel(String(i)).accessibilityAddTraits(
              style.tint == i ? .isSelected : [])
          }
        }.buttonStyle(.plain)
      } else {
        if let image = style.image {
          Image(nsImage: image).resizable().scaledToFit().frame(width: 88, height: 88)
        } else if b.layout.styles[tile.id]?.png != nil {
          Image(nsImage: NSWorkspace.shared.icon(forFile: tile.id)).resizable().frame(
            width: 88, height: 88)
        } else {
          Icon(tile: tile, side: 88, lib: b.library)
        }
        Button(tr("Choose Image…", "이미지 선택…"), action: choose).buttonStyle(.glass)
        if failed {
          Text(tr("Unable to load image", "이미지를 불러올 수 없습니다")).foregroundStyle(.secondary)
        }
        VStack(alignment: .leading) {
          Text(tr("Display Name", "표시 이름")).font(.headline)
          TextField(tile.name, text: $name)
          Text(tr("Search Aliases", "검색 별칭")).font(.headline).padding(.top, 8)
          TextField("Mail, Email, Inbox", text: $aliases)
        }.textFieldStyle(.roundedBorder)
      }
      Divider()
      HStack {
        Button(tr("Reset", "재설정")) {
          style = TileStyle()
          name = ""
          aliases = ""
          failed = false
        }
        Spacer()
        Button(tr("Cancel")) { b.customizing = nil }
        Button(tr("Done", "완료")) {
          let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
          style.name = value.isEmpty || value == tile.name ? nil : String(value.prefix(64))
          style.aliases = aliases.split(whereSeparator: { ",，、".contains($0) })
            .map { String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(64)) }
            .filter { !$0.isEmpty }.prefix(24).map { $0 }
          b.update { $0.styles[tile.id] = style == TileStyle() ? nil : style }
          b.customizing = nil
        }.buttonStyle(.glassProminent).keyboardShortcut(.defaultAction)
      }.buttonStyle(.glass)
    }.padding(24).frame(width: 420)
      .glassEffect(.regular.tint(.black.opacity(0.36)), in: .rect(cornerRadius: 30))
  }

  private func choose() {
    guard let window = NSApp.keyWindow else { return }
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image]
    panel.beginSheetModal(for: window) { response in
      guard response == .OK, let url = panel.url else { return }
      if let png = TileStyle.load(url) {
        style.png = png
        failed = false
      } else {
        failed = true
      }
    }
  }
}
