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
    let full = b.expanded || b.reduce
    let geometry = FolderGeometry(side: side)
    let w = geometry.viewport.width
    let h = geometry.viewport.height
    let radius: CGFloat = full ? 48 : icon * 0.2
    ZStack {
      ZStack {
        let plate = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Color.clear
          .frame(width: full ? w : icon * 0.82, height: full ? h : icon * 0.82)
          .glassEffect(.regular, in: plate)
          .contentShape(plate)
          .onTapGesture {}
        GridView(
          b: b, m: Metrics(area: geometry.grid, folder: true),
          folder: tile,
          thumbnail: full ? 0 : icon
        )
        .frame(width: w, height: h)
        .mask {
          plate.frame(width: full ? w : icon * 0.82, height: full ? h : icon * 0.82)
        }
        .allowsHitTesting(b.expanded)
      }.frame(width: w, height: h)
        .offset(full ? .zero : source)
        .animation(FolderHandoff.fade(expanded: b.expanded, reduced: b.reduce)) {
          $0.opacity(b.expanded ? 1 : 0)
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
  @State var moving: Int?
  @State var delta = CGSize.zero
  var body: some View {
    let cols = max(1, Int(ceil(sqrt(Double(b.count)))))
    let rows = (b.count + cols - 1) / cols
    let w = min(size.width * 0.86 / CGFloat(cols), size.height * 1.14 / CGFloat(rows))
    let h = w * 0.68
    let icon = min(w * 0.86 / CGFloat(b.layout.columns), h * 0.78 / CGFloat(b.layout.rows))
    ZStack(alignment: .topLeading) {
      ForEach(0..<b.layout.pages.count, id: \.self) { p in
        VStack {
          LazyVGrid(
            columns: Array(repeating: GridItem(.fixed(icon), spacing: 0), count: b.layout.columns),
            spacing: 0
          ) {
            ForEach(b.layout.pages[p]) { t in Icon(tile: t, side: icon, lib: b.library) }
          }.frame(width: w * 0.95, height: h * 0.88, alignment: .top).padding(.top, w * 0.018)
            .background(.white.opacity(p == b.page ? 0.23 : 0.09), in: .rect(cornerRadius: 22))
            .overlay(
              RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(p == b.page ? 0.85 : 0.23)))
          Text("\(p+1)").font(.headline)
        }
        .contentShape(Rectangle()).onTapGesture {
          b.page = p
          b.back()
        }
        .gesture(
          DragGesture().onChanged {
            moving = p
            delta = $0.translation
          }.onEnded { v in
            let x = p % cols + Int((v.translation.width / w).rounded())
            let y = p / cols + Int((v.translation.height / h).rounded())
            let to = y * cols + x
            moving = nil
            delta = .zero
            if x >= 0 && x < cols && b.layout.pages.indices.contains(to) {
              b.update { layout in
                let old = layout.pages.remove(at: p)
                layout.pages.insert(old, at: to)
              }
              b.page = to
            }
          }
        )
        .position(x: (CGFloat(p % cols) + 0.5) * w, y: (CGFloat(p / cols) + 0.5) * h)
        .offset(moving == p ? delta : .zero).zIndex(moving == p ? 1 : 0)
      }
    }.frame(width: CGFloat(cols) * w, height: CGFloat(rows) * h)
  }
}
struct Screen: View {
  @ObservedObject var b: Board
  @FocusState var search: Bool
  @Environment(\.accessibilityReduceTransparency) var opaque
  var body: some View {
    GeometryReader { geo in
      let s = geo.size
      let m = Metrics(
        area: CGSize(width: min(s.width * 0.86, s.height * 1.36), height: s.height * 0.70),
        folder: false, columns: b.layout.columns, lines: b.layout.rows)
      ZStack {
        Color.black.opacity(b.overview ? 0.46 : (opaque ? 0.38 : 0.19))
          .contentShape(Rectangle())
          .onTapGesture { b.back() }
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
                  .allowsHitTesting(b.group == nil && !b.organizing && b.pending == nil && !b.settings)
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
                    Button { b.marked.removeAll() } label: {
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
              GridView(b: b, m: m)
              Dots(b: b).modifier(ControlFocus(motion: b.entrance))
                .position(x: s.width / 2, y: s.height * 0.895)
              if !b.query.isEmpty && b.results.isEmpty {
                ContentUnavailableView.search(text: b.query).allowsHitTesting(false)
              }

            }
          }
          .frame(width: s.width, height: s.height).clipped()
          .animation(.easeInOut(duration: b.reduce ? 0.14 : 0.32)) {
            $0.blur(radius: b.expanded ? 12 : 0)
          }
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
            FolderView(b: b, tile: f, side: side, source: origin(f, m, s), icon: m.icon)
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
  func origin(_ f: Tile, _ m: Metrics, _ s: CGSize) -> CGSize {
    guard b.layout.pages.indices.contains(b.page), let i = b.layout.pages[b.page].firstIndex(of: f)
    else { return .zero }
    let c = m.center(i)
    return CGSize(width: c.x - m.area.width / 2, height: c.y - m.area.height / 2 - 9)
  }
}

private struct ModalFocus: ViewModifier {
  let radius: CGFloat
  func body(content: Content) -> some View { content.blur(radius: radius) }
}
private struct ModalLayer: View {
  @ObservedObject var b: Board
  var body: some View {
    let shown = b.settings || b.pending != nil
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
