import SwiftUI

struct ControlFocus: ViewModifier {
  @ObservedObject var motion: Entrance
  func body(content: Content) -> some View { content.blur(radius: motion.spread * 9) }
}
struct Dots: View {
  @ObservedObject var b: Board
  var inside = false
  var body: some View {
    let count = inside ? b.count : b.homeCount
    let index = inside ? (b.expanded ? b.sub : 0) : b.page
    HStack(spacing: 0) {
      ForEach(0..<count, id: \.self) { p in
        Button {
          b.go(p)
        } label: {
          Circle().fill(.white.opacity(p == index ? 1 : 0.4)).frame(width: 7, height: 7).frame(
            width: 20, height: 30)
        }.accessibilityLabel("\(p+1) / \(count)")
      }
      if !inside && b.query.isEmpty {
        Divider().frame(height: 13).padding(.horizontal, 7)
        Button {
          withAnimation(b.motion) { b.overview = true }
        } label: {
          Image(systemName: "square.grid.2x2").font(.system(size: 13, weight: .medium)).frame(
            width: 24, height: 30)
        }.help(tr("Edit Pages", "페이지 편집") + " (⌘P)")
        Button {
          b.configure()
        } label: {
          Image(systemName: "gearshape").frame(width: 26, height: 30)
        }.help(tr("Settings", "설정") + " (⌘,)")
      }
    }.buttonStyle(.plain).padding(.horizontal, 10).padding(.vertical, 2).glassEffect(.regular)
  }
}
struct FolderView: View {
  @ObservedObject var b: Board
  let tile: Tile
  let side: CGFloat
  let source: CGSize
  let icon: CGFloat
  @State private var title = ""
  @FocusState private var focused: Bool
  var body: some View {
    let full = b.expanded
    let geometry = FolderGeometry(side: side)
    let w = geometry.viewport.width
    let h = geometry.viewport.height
    let plate = FolderPlate(icon: icon, viewport: full ? geometry.viewport : nil)
    ZStack {
      ZStack {
        Color.clear.frame(width: plate.size.width, height: plate.size.height).contentShape(
          plate.shape
        )
        .onTapGesture {}
        .modifier(PageSwipe(b:b, folder:true))
        GridView(
          b: b, m: Metrics(area: geometry.grid, folder: true),
          folder: tile,
          thumbnail: full ? 0 : icon
        )
        .frame(width: w, height: h)
        .mask {
          plate.shape.frame(width: plate.size.width, height: plate.size.height)
        }
        .allowsHitTesting(b.expanded)
      }.frame(width: w, height: h)
        .offset(full ? .zero : source)

      if tile.rule != nil && b.items.isEmpty && b.expanded {
        Label(tr("No matching apps"), systemImage: tile.rule?.symbol ?? "folder")
          .font(.headline).foregroundStyle(.secondary).allowsHitTesting(false)
          .transition(.opacity)
      }
      // The controls occupy their final coordinates throughout the plate morph.
      Group {
        if b.editing {
          TextField("", text: $title).textFieldStyle(.plain).multilineTextAlignment(.center)
            .focused(
              $focused
            )
            .font(.system(size: 28, weight: .medium))
            .onAppear {
              title = tile.name
              focused = true
            }
            .onSubmit { commit() }
            .onChange(of: focused) { if !focused && b.editing { commit() } }
        } else {
          Button(tile.name) { b.editing = true }.buttonStyle(.plain).font(
            .system(size: 28, weight: .medium)
          ).lineLimit(1)
        }
      }.frame(width: side, height: 38)
        .offset(y: -h / 2 - 34).opacity(b.expanded ? 1 : 0)
        .animation(controls, value: b.expanded)
        .allowsHitTesting(b.expanded)
      if b.count > 1 {
        Dots(b: b, inside: true)
          .offset(y: h / 2 + 26)
          .opacity(b.expanded ? 1 : 0)
          .animation(controls, value: b.expanded)
          .allowsHitTesting(b.expanded)
      }
    }.frame(width: w, height: h)
      .onAppear { b.expand(tile.id) }
  }
  var controls: Animation {
    b.expanded ? .easeOut(duration: 0.13).delay(b.reduce ? 0 : 0.19) : .easeIn(duration: 0.085)
  }
  func commit() {
    let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
    if !name.isEmpty { b.update { $0.change(tile.id) { $0.name = name } } }
    b.editing = false
  }
}
struct Overview: View {
  @ObservedObject var b: Board
  let size: CGSize
  @State private var moving: Int?
  @State private var delta = CGSize.zero
  @State private var deletion: Int?
  @State private var parked = false

  private var pages: [[Tile]] { parked ? b.layout.parked : b.layout.pages }
  private var cols: Int {
    max(1, min(Int(size.width * 0.86 / 245), Int(ceil(sqrt(Double(pages.count))))))
  }
  private var width: CGFloat { min(size.width * 0.86 / CGFloat(cols), 410) }
  private var height: CGFloat { width * 0.62 }

  var body: some View {
    VStack(spacing: 22) {
      ZStack {
        Picker("", selection: $parked) {
          Text(tr("Edit Pages", "페이지 편집")).tag(false)
          Text(tr("Hidden Pages", "숨긴 페이지") + " (\(b.layout.parked.count))").tag(true)
        }.labelsHidden().pickerStyle(.segmented).frame(maxWidth: min(340, size.width * 0.52))
        HStack {
          Spacer()
          Button(tr("Done", "완료")) { b.back() }.buttonStyle(.glassProminent)
        }
      }
      ScrollView {
        if pages.isEmpty {
          ContentUnavailableView(tr("Hidden Pages", "숨긴 페이지"), systemImage: "eye.slash")
            .frame(minHeight: size.height * 0.5)
        }
        LazyVGrid(
          columns: Array(repeating: GridItem(.fixed(width), spacing: 0), count: cols), spacing: 24
        ) {
          ForEach(pages.indices, id: \.self) { i in
            if pages.indices.contains(i) { preview(i, pages[i]) }
          }
        }.padding(.vertical, 10)
      }.scrollBounceBehavior(.basedOnSize)
    }
    .frame(width: size.width * 0.9, height: size.height * 0.8)
    .onChange(of: parked) {
      moving = nil
      delta = .zero
    }
    .alert(
      tr("Delete Page?", "페이지를 삭제할까요?"),
      isPresented: Binding(
        get: { deletion != nil }, set: { if !$0 { deletion = nil } }
      ), presenting: deletion
    ) { i in
      Button(tr("Cancel"), role: .cancel) {}
      Button(tr("Delete Page", "페이지 삭제"), role: .destructive) {
        change { $0.deletePage(i, parked: parked) }
      }
    } message: { _ in
      Text(
        tr(
          "Apps will move to Hidden Apps. Folders on this page will be removed.",
          "앱은 숨긴 앱으로 이동하고 이 페이지의 폴더는 해제됩니다."))
    }
  }
  private func change(_ edit: (inout Layout) -> Void) {
    let anchor = b.tiles(b.page).first?.id
    b.update(edit)
    if let anchor, let p = b.layout.pages.firstIndex(where: { $0.contains { $0.id == anchor } }) {
      b.page = p
    }
    b.home = b.page
    if b.layout.parked.isEmpty { parked = false }
  }
  private func preview(_ i: Int, _ tiles: [Tile]) -> some View {
    let icon = min(width * 0.84 / CGFloat(b.layout.columns), height * 0.82 / CGFloat(b.layout.rows))
    return VStack(spacing: 10) {
      LazyVGrid(
        columns: Array(repeating: GridItem(.fixed(icon), spacing: 0), count: b.layout.columns),
        spacing: 0
      ) {
        ForEach(tiles) { t in Icon(tile: t, side: icon, lib: b.library) }
      }
      .frame(width: width * 0.93, height: height, alignment: .center)
      .glassEffect(.regular, in: .rect(cornerRadius: 22))
      .overlay {
        if !parked && b.page == i {
          RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.85), lineWidth: 2)
        }
      }.contentShape(Rectangle())
      .onTapGesture {
        if parked {
          change { $0.unpark(i) }
        } else {
          b.page = i
          b.home = i
          b.back()
        }
      }
      .simultaneousGesture(
        DragGesture(minimumDistance: 8).onChanged { v in
          guard !parked else { return }
          moving = i
          delta = v.translation
        }.onEnded { v in
          moving = nil
          delta = .zero
          let x = i % cols + Int((v.translation.width / width).rounded())
          let y = i / cols + Int((v.translation.height / (height + 62)).rounded())
          let to = y * cols + x
          guard !parked, x >= 0, x < cols, pages.indices.contains(to), pages.indices.contains(i)
          else { return }
          change { layout in
            let old = layout.pages.remove(at: i)
            layout.pages.insert(old, at: to)
          }
        })
      HStack(spacing: 16) {
        Button {
          change { if parked { $0.unpark(i) } else { $0.park(i) } }
        } label: {
          Image(systemName: parked ? "eye" : "eye.slash")
        }.help(parked ? tr("Restore") : tr("Hide")).disabled(!parked && pages.count < 2)
        Text(String(i + 1)).font(.headline.monospacedDigit())
        Button(role: .destructive) {
          deletion = i
        } label: {
          Image(systemName: "trash")
        }.help(tr("Delete Page", "페이지 삭제")).disabled(!parked && pages.count < 2)
      }.buttonStyle(.glass)
    }.offset(moving == i ? delta : .zero).zIndex(moving == i ? 1 : 0)
  }
}
struct Screen: View {
  @ObservedObject var b: Board
  @FocusState var search: Bool
  @Environment(\.accessibilityReduceTransparency) var opaque
  var body: some View {
    GeometryReader { geo in
      let s = geo.size
      let look = b.layout.appearance
      let m = Metrics(
        area: CGSize(
          width: min(s.width * 0.86, s.height * 1.36) * look.spacing,
          height: s.height * 0.70 * look.spacing),
        folder: false, columns: b.layout.columns, lines: b.layout.rows, scale: look.scale,
        spacing: look.spacing)
      ZStack {
        Color.black.opacity(b.overview ? 0.46 : (opaque ? 0.38 : 0.19))
          .contentShape(Rectangle())
          .onTapGesture { b.back() }
          .modifier(PageSwipe(b:b, folder:false))
        if !b.overview {
          ZStack {
            Group {
              ZStack {
                HStack(spacing: 8) {
                  Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.8))
                  TextField(
                    "", text: $b.query,
                    prompt: Text(tr("Search", "검색")).foregroundColor(.white.opacity(0.8))
                  )
                  // Re-enabling the native field during layout animation can leave
                  // a blank system suggestion panel under the search bar.
                  .allowsHitTesting(
                    b.group == nil && !b.organizing && b.pending == nil && !b.settings
                  )
                  .autocorrectionDisabled()
                  .focused($search).textFieldStyle(.plain).font(.system(size: 16))
                  .onAppear { search = true }
                  .onChange(of: b.focus) { search = true }
                  if !b.query.isEmpty {
                    Button {
                      b.query = ""
                      search = true
                    } label: {
                      Image(systemName: "xmark.circle.fill")
                    }.buttonStyle(.plain)
                  }
                }
                .opacity(b.marked.isEmpty ? 1 : 0)
                .allowsHitTesting(!b.organizing)
                .accessibilityHidden(!b.marked.isEmpty)
                if !b.marked.isEmpty {
                  HStack(spacing: 12) {
                    Label(String(b.marked.count), systemImage: "checkmark.circle.fill")
                      .monospacedDigit()
                    Button(tr("Hide")) {
                      let ids = b.marked
                      b.update { $0.hide(ids, catalog: b.library.catalog) }
                    }
                    Button {
                      b.marked.removeAll()
                    } label: {
                      Image(systemName: "xmark.circle.fill")
                    }.accessibilityLabel(tr("Cancel"))
                  }.buttonStyle(.plain)
                }
              }
              .transaction { $0.animation = nil }
              .padding(.horizontal, 16).frame(width: 272, height: 40)
              .glassEffect(.regular)
              .modifier(ControlFocus(motion: b.entrance))
              .position(x: s.width / 2, y: s.height * 0.085)
              .blur(radius: b.expanded ? 12 : 0)
              GridView(b: b, m: m)
              Dots(b: b).modifier(ControlFocus(motion: b.entrance))
                .position(x: s.width / 2, y: s.height * 0.895)
                .blur(radius: b.expanded ? 12 : 0)
              if !b.query.isEmpty && b.results.isEmpty {
                ContentUnavailableView.search(text: b.query).allowsHitTesting(false)
              }

            }
          }
          .frame(width: s.width, height: s.height).clipped()
          .allowsHitTesting(b.group == nil)
          .accessibilityHidden(b.group != nil)
          .onChange(of: b.group) { if b.group != nil { search = false } }
          .onChange(of: b.organizing) { if b.organizing { search = false } }
          .onChange(of: b.settings) { if b.settings { search = false } }
          if b.organizing {
            Button(tr("Done", "완료")) { b.organize(false) }.buttonStyle(.glassProminent)
              .position(x: s.width * 0.91, y: s.height * 0.085).zIndex(2)
          }
          if let f = b.folder {
            let side = FolderGeometry.side(forHeight: s.height)
            FolderView(b: b, tile: f, side: side, source: origin(f, m), icon: m.icon)
              .zIndex(1).transition(.identity)
          }
        } else {
          Overview(b: b, size: s).transition(
            .opacity.combined(with: .scale(scale: b.reduce ? 1 : 1.2)))
        }
        ModalLayer(b: b).zIndex(5)
      }.frame(width: s.width, height: s.height).clipped()

        .foregroundStyle(.white).preferredColorScheme(.dark)
    }.ignoresSafeArea()
  }
  func origin(_ f: Tile, _ m: Metrics) -> CGSize {
    guard b.layout.pages.indices.contains(b.page), let i = b.layout.pages[b.page].firstIndex(of: f)
    else { return .zero }
    return m.folderOrigin(i)
  }
}

private struct ModalFocus: ViewModifier {
  let radius: CGFloat
  func body(content: Content) -> some View { content.blur(radius: radius) }
}
private struct ModalLayer: View {
  @ObservedObject var b: Board
  var body: some View {
    let shown = b.settings || b.pending != nil || b.customizing != nil
    let transition: AnyTransition =
      b.reduce
      ? .opacity
      : .opacity.combined(with: .scale(scale: 0.94)).combined(with: .offset(y: 10)).combined(
        with: .modifier(active: ModalFocus(radius: 7), identity: ModalFocus(radius: 0)))
    ZStack {
      if shown {
        Color.black.opacity(0.28).contentShape(Rectangle()).onTapGesture { b.back() }
          .transition(.opacity).zIndex(1)
      }
      if let tile = b.pending {
        Review(b: b, tile: tile).id(tile.id).transition(transition).zIndex(2)
      } else if let tile = b.customizing {
        StyleEditor(b: b, tile: tile).id(tile.id).transition(transition).zIndex(2)
      } else if b.settings {
        Preferences(b: b).transition(transition).zIndex(2)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .allowsHitTesting(shown)
    .animation(
      b.reduce
        ? .linear(duration: 0.13)
        : shown ? .spring(duration: 0.3, bounce: 0.04) : .easeInOut(duration: 0.19), value: shown)
  }
}

// Only the space behind cells owns this gesture. Dragging a cell still moves it.
private struct PageSwipe: ViewModifier {
  let b: Board
  let folder: Bool
  @GestureState private var dragging = false
  @State private var active = false

  func body(content: Content) -> some View {
    content.simultaneousGesture(
      DragGesture(minimumDistance: 6, coordinateSpace: .global)
        .updating($dragging) { _, state, _ in state = true }
        .onChanged { value in
          guard folder == (b.group != nil), !folder || b.expanded, b.visible,
            b.drag == nil, !b.overview, !b.settings, b.pending == nil, b.customizing == nil,
            b.count > 1 else { return }
          let delta = value.translation
          guard active || abs(delta.width) > abs(delta.height) else { return }
          active = true
          let span = folder ? FolderGeometry(side: FolderGeometry.side(forHeight: b.height)).viewport.width : b.width
          b.slide.pan(delta.width, page: b.current, count: b.count, width: span)
        }
        .onEnded { value in
          guard active else { return }
          active = false
          let span = folder ? FolderGeometry(side: FolderGeometry.side(forHeight: b.height)).viewport.width : b.width
          b.go(b.current + Slide.pageDelta(distance:value.translation.width, predicted:value.predictedEndTranslation.width,width:span))
        }
    )
    .onChange(of: dragging) {
      if !dragging && active {
        active = false
        withAnimation(b.motion) { b.slide.reset() }
      }
    }
  }
}
