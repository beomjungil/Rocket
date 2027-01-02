import SwiftUI

private let W: CGFloat = 344
private let H: CGFloat = 586
private let motion = Animation.timingCurve(0.2, 0.76, 0.2, 1, duration: 0.36)

@MainActor final class CompactModel: ObservableObject {
  let b: Board
  let storage: UserDefaults
  var groupKeys: [String] = []
  @Published var editing = false
  @Published var folder: Int?
  @Published var text = "" { didSet { updateMatches() } }
  @Published var list = false
  @Published var groups: [(String, [String])] = []
  @Published var matches: [String] = []
  @Published private(set) var selectedID: String?

  func moveSelection(_ delta: Int) {
    guard !matches.isEmpty else { return }
    let current = selectedID.flatMap { matches.firstIndex(of: $0) } ?? 0
    selectedID = matches[min(matches.count - 1, max(0, current + delta))]
  }

  func launchSelection() {
    if !editing, all, let selectedID { launch(selectedID) }
  }
  var apps: [String] = []
  var all: Bool { list || !text.isEmpty }
  var lib: Library { b.library }
  init(_ board: Board, storage: UserDefaults = .standard) {
    b = board
    self.storage = storage
  }
  func title(_ id: String) -> String { lib.catalog[id].map(lib.title) ?? "" }
  func launch(_ id: String) {
    guard let tile = lib.catalog[id], !b.layout.hidden.contains(id) else { return }
    b.open(tile)
  }
  func updateMatches() {
    matches = text.isEmpty ? apps : lib.search(text, excluding: b.layout.hidden).map(\.id)
    if !text.isEmpty && editing { matches = ordered(matches, key: "list") }
    selectedID = matches.first
  }
  func prepare() {
    let ids = b.layout.all.filter { $0.rule == nil }.flatMap(\.apps).filter {
      lib.catalog[$0] != nil && !b.layout.hidden.contains($0)
    }
    apps = lib.catalog.keys.filter { !b.layout.hidden.contains($0) }.sorted {
      title($0).localizedStandardCompare(title($1)) == .orderedAscending
    }
    apps = ordered(apps, key: "list")
    // Stable sorting keeps the user’s layout order for ties and new installs.
    let ranked = ids.sorted { lib.launches[$0, default: 0] > lib.launches[$1, default: 0] }
    let recent = ids.filter { lib.recent[$0] != nil }.sorted {
      lib.recent[$0, default: .distantPast] > lib.recent[$1, default: .distantPast]
    }
    var buckets = Array(repeating: [String](), count: 4)
    for id in ranked {
      if lib.smartCategories[id] == nil {
        lib.smartCategories[id] =
          Bundle(path: id)?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String
          ?? ""
      }
      let tag = lib.smartCategories[id] ?? ""
      let name = URL(fileURLWithPath: id).deletingPathExtension().lastPathComponent
      let index: Int
      if tag.hasSuffix("social-networking")
        || ["Messages", "FaceTime", "Phone", "Contacts", "Discord", "Slack", "KakaoTalk", "Mail"]
          .contains(name)
      {
        index = 1
      } else if ["graphics-design", "photography", "video"].contains(where: tag.hasSuffix)
        || ["Photos", "Preview", "Freeform", "Figma", "Photo Booth"].contains(name)
      {
        index = 2
      } else if ["games", "entertainment", "music", "sports", "news", "books"].contains(
        where: tag.hasSuffix)
        || ["Music", "Podcasts", "TV", "Books", "Chess", "Games"].contains(name)
      {
        index = 3
      } else {
        index = 0
      }
      buckets[index].append(id)
    }
    var items = [(tr("Suggestions"), Array(ranked.prefix(4)))]
    if !recent.isEmpty {
      items.append((SmartRule.recent.title, Array(recent.prefix(4))))
    } else {
      items.append((tr("Utilities"), Array(ranked.filter { $0.contains("/Utilities/") }.prefix(4))))
    }
    for (i, title) in [tr("Productivity"), tr("Social"), tr("Creativity"), tr("Entertainment")]
      .enumerated()
    {
      items.append((title, buckets[i]))
    }
    reset()
    let keys = [
      "suggestions", recent.isEmpty ? "utilities" : "recent", "productivity", "social",
      "creativity", "entertainment",
    ]
    let active = zip(keys, items).filter { !$0.1.1.isEmpty }
    groupKeys = active.map { $0.0 }
    groups = active.map { key, item in (item.0, ordered(item.1, key: key)) }
  }
  func reset() {
    editing = false
    folder = nil
    list = false
    text = ""
  }
  func back() {
    if editing {
      editing = false
      return
    }
    if all || folder != nil {
      withAnimation(b.reduce ? nil : motion) { reset() }
    } else {
      b.close()
    }
  }
}

struct CompactRoot: View {
  @ObservedObject var m: CompactModel
  @ObservedObject var entrance: Entrance
  let anchor: UnitPoint
  let scale: CGFloat
  var body: some View {
    Drawer(m: m).scaleEffect(scale).frame(width: W * scale, height: H * scale)
      .scaleEffect(1 - 0.82 * entrance.spread, anchor: anchor)
      .padding(16)
  }
}
private struct Item: View {
  @ObservedObject var model: CompactModel
  let group: Int
  let id: String
  let side: CGFloat
  @State var hover = false
  var body: some View {
    if let tile = model.lib.catalog[id] {
      Icon(tile: tile, side: side, lib: model.lib)
        .overlay { if side > 40 { AppIndicators(path: id) } }
        .scaleEffect(hover && !model.editing ? 1.08 : 1).animation(
          .easeOut(duration: 0.13), value: hover
        )
        .modifier(Wiggle(on: side > 40 && model.editing && !model.b.reduce, seed: id.hashValue))
        .modifier(CompactActions(m: model, id: id, group: group, preview: side <= 40))
        .onHover { hover = $0 }.help(model.title(id)).accessibilityLabel(model.title(id))
    }
  }
}
private struct Header: View {
  @ObservedObject var m: CompactModel
  @FocusState var editing: Bool
  var body: some View {
    HStack(spacing: 10) {
      if let i = m.folder {
        Button {
          m.back()
        } label: {
          Image(systemName: "chevron.backward").frame(width: 37, height: 37).contentShape(Circle())
        }.buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).accessibilityLabel(
          tr("Back"))
        Spacer()
        Text(m.groups[i].0).font(.system(size: 16, weight: .semibold))
        Spacer()

      } else {
        HStack(spacing: 8) {
          Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium))
          TextField("", text: $m.text, prompt: Text(tr("Search")).foregroundStyle(.secondary))
            .autocorrectionDisabled()
            .textFieldStyle(.plain).font(.system(size: 14)).focused($editing).onSubmit {
              m.launchSelection()
            }
          if !m.text.isEmpty {
            Button {
              m.text = ""
            } label: {
              Image(systemName: "xmark.circle.fill")
            }.buttonStyle(.plain)
          }
        }.foregroundStyle(.primary).padding(.horizontal, 14).frame(height: 37)
          .background(.black.opacity(0.115), in: Capsule())
          .contentShape(Capsule()).onTapGesture { editing = true }
        Button {
          withAnimation(m.b.reduce ? nil : motion) { if m.all { m.reset() } else { m.list = true } }
        } label: {
          Image(systemName: m.all ? "chevron.backward" : "list.bullet").font(
            .system(size: 16, weight: .medium)
          ).frame(width: 37, height: 37).contentShape(Circle())
        }.help(m.all ? tr("Back") : tr("Apps")).buttonStyle(.plain).glassEffect(
          .regular.interactive(), in: .circle)
      }
      if m.editing {
        Button(tr("Done")) { m.editing = false }.buttonStyle(.glassProminent)
      } else {
        Button {
          m.b.configure()
        } label: {
          Image(systemName: "gearshape").font(.system(size: 16, weight: .medium)).frame(
            width: 37, height: 37
          ).contentShape(Circle())
        }.buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).help(tr("Settings"))
      }
    }.task(id: m.folder) {
      guard m.folder == nil else {
        editing = false
        return
      }
      await Task.yield()
      if !Task.isCancelled { editing = true }
    }.frame(
      height: 38
    ).padding(.horizontal, 18).padding(.top, 17)
  }
}
private struct Category: View {
  @Environment(\.colorScheme) private var scheme
  @ObservedObject var m: CompactModel
  let index: Int
  var full: Bool { m.folder == index }
  var ids: [String] { m.groups[index].1 }
  @State private var scrollReady = false
  func expand() {
    guard m.folder == nil else { return }
    withAnimation(m.b.reduce ? nil : motion, completionCriteria: .removed) {
      m.folder = index
    } completion: {
      if full { scrollReady = true }
    }
  }
  var body: some View {
    let w: CGFloat = full ? 308 : 144
    let h: CGFloat = full ? 498 : 137
    let apps = ids
    ZStack {
      RoundedRectangle(cornerRadius: full ? 30 : 27, style: .continuous)
        .fill(.white.opacity(scheme == .dark ? 0.115 : 0.36))
        .strokeBorder(.white.opacity(scheme == .dark ? 0.12 : 0.35), lineWidth: 0.5)
        .frame(width: w, height: h)
        .contentShape(.rect(cornerRadius: 29)).onTapGesture { if !full { expand() } }
      // During the morph only move the visible icons. Mount the scrolling grid
      // at its final size so AppKit never resizes a scroll viewport mid-flight.
      ZStack {
        // Keep the same cells alive for the reverse morph, too.
        let scrolling = full && scrollReady && apps.count > 12
        ZStack {
          ForEach(Array(apps.prefix(full ? 15 : 7).enumerated()), id: \.element) { k, id in
            let mini = apps.count > 4 && k >= 3
            let dx = mini ? CGFloat((k - 3) % 2) * 28 + 16 : CGFloat(k % 2) * 62 - 31
            let dy = mini ? CGFloat((k - 3) / 2) * 28 + 16 : CGFloat(k / 2) * 59 - 29.5
            let x = full ? CGFloat(k % 3 - 1) * 96 : dx
            let y = full ? CGFloat(k / 3) * 110 + 57 : dy + h / 2
            cell(id, side: full ? 70 : mini ? 30 : 61, mini: mini)
              .position(x: x + w / 2, y: y)
              .transition(.opacity)
          }
        }.animation(nil) { view in view.opacity(scrolling ? 0 : 1) }
        if scrolling {
          ScrollView {
            LazyVGrid(
              columns: Array(repeating: GridItem(.fixed(96), spacing: 0), count: 3), spacing: 0
            ) {
              ForEach(apps, id: \.self) { id in
                cell(id, side: 70, mini: false)
                  .frame(width: 96, height: 110)
              }
            }.padding(.top, 2).padding(.bottom, 12)
          }.frame(width: 308, height: 498).scrollIndicators(.never).transition(.identity)
        }
      }.frame(width: w, height: h).clipShape(.rect(cornerRadius: 27))
        .onAppear { if full { scrollReady = true } }
        .onChange(of: full) { if !full { scrollReady = false } }
      if !full && apps.count > 4 {
        Button(action: expand) {
          Color.clear.frame(width: 58, height: 56).contentShape(Rectangle())
        }.buttonStyle(.plain).offset(x: 30, y: 30).help(m.groups[index].0)
      }
      Button(action: expand) {
        Text(m.groups[index].0).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
          .minimumScaleFactor(0.75).frame(width: 144, height: 23)
      }
      .buttonStyle(.plain).offset(y: 82).opacity(full ? 0 : 1).allowsHitTesting(!full)
    }.frame(width: w, height: h)
  }

  private func cell(_ id: String, side: CGFloat, mini: Bool) -> some View {
    ZStack {
      Item(model: m, group: index, id: id, side: side).allowsHitTesting(full || !mini)
      Text(m.title(id)).font(.system(size: 12, weight: .medium)).lineLimit(1).frame(width: 91)
        .offset(y: 44).opacity(full ? 1 : 0).allowsHitTesting(false)
    }.frame(width: side, height: side)
  }
}
private struct Drawer: View {
  @ObservedObject var m: CompactModel
  var body: some View {
    ZStack(alignment: .top) {
      ZStack {
        ForEach(m.groups.indices, id: \.self) { i in
          let selected = m.folder == i
          let muted = m.folder != nil && !selected
          Category(m: m, index: i)
            .position(
              x: selected ? W / 2 : CGFloat(i % 2) * 162 + 91,
              y: selected ? 319 : CGFloat(i / 2) * 169 + 139
            )
            .blur(radius: muted ? 12 : 0).opacity(muted ? 0 : 1).allowsHitTesting(!muted).zIndex(
              selected ? 1 : 0)
        }
      }.frame(width: W, height: H)
        .opacity(m.all ? 0 : 1).blur(radius: m.all ? 9 : 0).allowsHitTesting(!m.all)
      if m.all {
        ScrollViewReader { proxy in
          ScrollView {
            LazyVStack(spacing: 2) {
              ForEach(m.matches, id: \.self) { id in
                HStack(spacing: 12) {
                  if let tile = m.lib.catalog[id] {
                    Icon(tile: tile, side: 43, lib: m.lib).overlay { AppIndicators(path: id) }
                      .modifier(Wiggle(on: m.editing && !m.b.reduce, seed: id.hashValue))
                  }
                  Text(m.title(id)).font(.system(size: 14, weight: .medium)).lineLimit(1)
                  Spacer()
                }.padding(.horizontal, 10).frame(height: 51)
                  .background(
                    m.selectedID == id ? Color.accentColor.opacity(0.32) : .clear,
                    in: .rect(cornerRadius: 12)
                  )
                  .contentShape(Rectangle())
                  .modifier(CompactActions(m: m, id: id, group: nil)).id(id)
                  .accessibilityAddTraits(m.selectedID == id ? .isSelected : [])
              }
              if m.matches.isEmpty {
                Text(tr("No matching apps")).foregroundStyle(.secondary).padding(.top, 135)
              }
            }
          }.onChange(of: m.selectedID) {
            if let id = m.selectedID { proxy.scrollTo(id) }
          }
        }.id(m.text).frame(width: 304, height: 495).padding(.top, 69).transition(.opacity)
      }
      if m.groups.isEmpty && !m.all { Text(tr("No matching apps")).padding(.top, 120) }
      Header(m: m)
    }.frame(width: W, height: H)
      .glassEffect(.regular, in: .rect(cornerRadius: 36))
      .shadow(color: .black.opacity(0.14), radius: 12, y: 5)

      .animation(.easeInOut(duration: 0.18), value: m.all)
  }
}

struct CompactPlacement {
  let frame: CGRect
  let anchor: UnitPoint
  let scale: CGFloat

  init(screen: CGRect, visible: CGRect, edge: DockEdge, point: CGPoint?, corner: HotCorner = .off) {
    let area = visible.insetBy(dx: 8, dy: 8)
    if corner != .off {
      // AppKit measures y from the bottom, SwiftUI scales from the top.
      let left = corner == .topLeft || corner == .bottomLeft
      let top = corner == .topLeft || corner == .topRight
      let factor = min(1, area.width / W, area.height / H)
      scale = factor
      anchor = UnitPoint(x: left ? 0 : 1, y: top ? 0 : 1)
      frame = CGRect(
        x: left ? area.minX : area.maxX - W * factor,
        y: top ? area.maxY - H * factor : area.minY,
        width: W * factor, height: H * factor
      ).insetBy(dx: -16, dy: -16)
      return
    }
    let gap: CGFloat = 68
    let bottom =
      edge == .bottom
      ? min(area.maxY - H * 0.5, max(screen.minY + gap, area.minY, (point?.y ?? screen.minY) + 35))
      : area.minY
    let factor = max(0.1, min(1, (area.maxY - bottom) / H, (area.width - 68) / W))
    scale = factor
    let w = W * factor
    let h = H * factor
    let x: CGFloat
    let y: CGFloat
    if edge == .bottom {
      let center = point?.x ?? area.midX
      x = min(area.maxX - w, max(area.minX, center - w / 2))
      y = bottom
      anchor = UnitPoint(x: min(1, max(0, (center - x) / w)), y: 1)
    } else {
      let center = point?.y ?? area.midY
      let proposed =
        edge == .left
        ? max(area.minX, screen.minX + gap, (point?.x ?? screen.minX) + 35)
        : min(area.maxX, screen.maxX - gap, (point?.x ?? screen.maxX) - 35) - w
      x = min(area.maxX - w, max(area.minX, proposed))
      y = min(area.maxY - h, max(area.minY, center - h / 2))
      anchor = UnitPoint(x: edge == .left ? 0 : 1, y: min(1, max(0, 1 - (center - y) / h)))
    }
    frame = CGRect(x: x, y: y, width: w, height: h).insetBy(dx: -16, dy: -16)
  }
}

extension Controller {
  func presentCompact(on screen: NSScreen) {
    let place = CompactPlacement(
      screen: screen.frame, visible: screen.visibleFrame, edge: dockEdge, point: dockPoint,
      corner: openingCorner)
    let view = CompactRoot(
      m: compactModel, entrance: b.entrance, anchor: place.anchor, scale: place.scale)
    let host = NSHostingView(rootView: LocalizedRoot(content: view))
    host.sizingOptions = []
    panel.appearance = nil
    panel.setFrame(place.frame, display: false)
    panel.contentView = host
  }

  func reviewChanged() {
    guard compact, b.visible, let screen = panel.screen else { return }
    if let tile = b.pending {
      let host = NSHostingView(rootView: LocalizedRoot(content: CompactReview(b: b, tile: tile)))
      host.sizingOptions = []
      let area = screen.visibleFrame
      let height = min(area.height, 640)
      panel.appearance = NSAppearance(named: .darkAqua)
      panel.contentView = host
      panel.setFrame(
        CGRect(x: area.midX - 300, y: area.midY - height / 2, width: 600, height: height),
        display: true)
    } else {
      compactModel.refreshAfterReview()
      presentCompact(on: screen)
    }
    panel.makeKeyAndOrderFront(nil)
  }

  func settingsChanged() {
    guard b.visible, let screen = panel.screen ?? NSScreen.main else { return }
    if !b.settings && compact != (LauncherMode.current() == .compact) {
      panel.alphaValue = 0
      b.entrance.spread = 1
      show()
      return
    }
    guard compact else { return }
    if b.settings {
      let host = NSHostingView(rootView: LocalizedRoot(content: CompactSettings(b: b)))
      host.sizingOptions = []
      let area = screen.visibleFrame
      b.height = area.height
      b.width = area.width
      panel.appearance = NSAppearance(named: .darkAqua)
      panel.contentView = host
      let size = CGSize(width: min(558, area.width), height: min(670, area.height))
      panel.setFrame(
        CGRect(
          x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width,
          height: size.height), display: true)
    } else {
      compactModel.prepare()
      presentCompact(on: screen)
    }
    panel.makeKeyAndOrderFront(nil)
  }
}

private struct CompactSettings: View {
  @ObservedObject var b: Board
  @State private var appeared = false
  var body: some View {
    Preferences(b: b).padding(16)
      .opacity(appeared ? 1 : 0)
      .scaleEffect(appeared || b.reduce ? 1 : 0.94)
      .onAppear { withAnimation(.easeOut(duration: 0.2)) { appeared = true } }
  }
}

private struct CompactReview: View {
  let b: Board
  let tile: Tile
  @State private var appeared = false
  var body: some View {
    Review(b: b, tile: tile).padding(16).opacity(appeared ? 1 : 0)
      .scaleEffect(appeared || b.reduce ? 1 : 0.94)
      .onAppear { withAnimation(.easeOut(duration: 0.2)) { appeared = true } }
  }
}
