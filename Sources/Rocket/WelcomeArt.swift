import SwiftUI

// One set of views stays mounted from the pinch through the folder opening.
// Positions are in a 560 x 280 point demonstration, independent of the user's layout.
struct TourScene {
  static let names = ["Mail", "Photos", "Notes", "Music", "Maps",
                      "Books", "Clock", "Calculator", "Reminders", "Podcasts"]
  let titles = names.map { RocketLanguage.current.localizedString(
    forKey: "demo." + $0, value: $0, table: nil) }
  static let order = [0, 2, 3, 1, 4, 5, 6, 7, 8, 9]
  static func slot(_ i: Int) -> CGPoint {
    CGPoint(x: 80 + (i % 5) * 100, y: 109 + (i / 5) * 101)
  }
  var query = ""
  var rearranged = false
  var cursor: CGPoint?
  var holding = false
  var lifted = false
  var editing = false
  var drop = false
  var folder = false
  var expanded = false
  var opening = false
  var revealed = true

  func position(_ i: Int) -> CGPoint {
    if folder && (i == 1 || i == 4) {
      if expanded { return CGPoint(x: i == 1 ? 228 : 332, y: 157) }
      return CGPoint(x: Self.slot(3).x + (i == 1 ? -12 : 12), y: 97)
    }
    if i == 1 && lifted, let cursor { return cursor }
    let items = rearranged ? Self.order : Array(Self.names.indices)
    if !query.isEmpty {
      let hits = items.filter { titles[$0].lowercased().contains(query.lowercased()) }
      if let index = hits.firstIndex(of: i) { return Self.slot(index) }
    }
    if folder && i > 4 { return Self.slot(i - 1) }
    return Self.slot(items.firstIndex(of: i) ?? i)
  }
}

struct TourGrid: View {
  let step: WelcomeStep
  let trackpad: Bool
  let replay: Int
  @State private var scene = TourScene()
  @Environment(\.accessibilityReduceMotion) private var reduce
  private static let icons = TourScene.names.map {
    NSWorkspace.shared.icon(forFile: "/System/Applications/\($0).app")
  }

  var body: some View {
    ZStack {
      ZStack {
        HStack(spacing: 6) {
          Image(systemName: "magnifyingglass")
          Text(scene.query.isEmpty ? tr("Search", "검색") : scene.query)
          if step == .search {
            Capsule().fill(Color.accentColor).frame(width: 2, height: 15)
          }
        }.font(.system(size: 14)).frame(width: 198, height: 29)
          .background(.white.opacity(0.11), in: Capsule())
          .overlay(Capsule().stroke(.white.opacity(0.16)))
          .position(x: 280, y: 25)
          .blur(radius: scene.expanded ? 6 : 0)
        if scene.folder || scene.drop {
          RoundedRectangle(cornerRadius: scene.expanded ? 33 : 15, style: .continuous)
            .fill(.regularMaterial).overlay {
              RoundedRectangle(cornerRadius: scene.expanded ? 33 : 15)
                .stroke(.white.opacity(0.28))
            }
            .frame(width: scene.expanded ? 270 : 64, height: scene.expanded ? 150 : 64)
            .position(scene.expanded ? CGPoint(x: 280, y: 161) : TourScene.slot(scene.folder ? 3 : 4))
            .zIndex(2)
        }
        if scene.folder && !scene.expanded {
          Text(tr("Travel", "여행")).font(.system(size: 12, weight: .medium))
            .position(x: TourScene.slot(3).x, y: 151)
        }
        ForEach(TourScene.names.indices, id: \.self) { i in
          tile(i)
        }
        if let cursor = scene.cursor {
          ZStack {
            Circle().stroke(.white.opacity(0.7), lineWidth: 1.6)
              .frame(width: 40, height: 40).opacity(scene.holding ? 1 : 0)
              .scaleEffect(scene.holding ? 1 : 0.55)
            Image(systemName: "cursorarrow").font(.system(size: 26, weight: .bold))
              .foregroundStyle(.white).shadow(color: .black.opacity(0.8), radius: 2)
              .offset(x: 7, y: 10)
          }.position(x: cursor.x + 10, y: cursor.y + 12).zIndex(6)
        }
      }
      .scaleEffect(scene.revealed || reduce ? 1 : 1.18)
      .opacity(scene.revealed ? 1 : 0)
      .blur(radius: scene.revealed || reduce ? 0 : 6)
      if scene.opening {
        if trackpad {
          FingerPad(progress: scene.revealed ? 1 : 0)
            .scaleEffect(scene.revealed ? 0.7 : 1)
        } else {
          KeyCaps(pressed: scene.revealed)
        }
      }
    }
    .frame(width: 560, height: 280)
    .accessibilityHidden(true)
    .task(id: "\(step.rawValue)-\(replay)-\(reduce)") {
      do { try await play() } catch { /* The next page owns the scene. */ }
    }
  }

  private func tile(_ i: Int) -> some View {
    let inside = scene.folder && (i == 1 || i == 4)
    let miniature = inside && !scene.expanded
    let hidden = !scene.titles[i].lowercased().contains(scene.query.lowercased()) && !scene.query.isEmpty
    let dragging = i == 1 && scene.lifted
    return Image(nsImage: Self.icons[i]).resizable().frame(width: 72, height: 72)
      .overlay(alignment: .bottom) {
        Text(scene.titles[i]).font(.system(size: 12, weight: .medium))
          .lineLimit(1).minimumScaleFactor(0.72).frame(width: 96).shadow(radius: 2).offset(y: 14).opacity(miniature || dragging ? 0 : 1)
      }
      .modifier(TourJiggle(active: scene.editing && !dragging && !reduce, index: i))
      .scaleEffect(miniature ? 0.31 : dragging ? 1.15 : (scene.holding && i == 1 ? 0.9 : 1))
      .opacity(hidden ? 0 : (scene.expanded && !inside ? 0.35 : 1))
      .blur(radius: scene.expanded && !inside && !reduce ? 6 : 0)
      .position(scene.position(i))
      .zIndex(dragging ? 5 : inside || (scene.drop && i == 4) ? 3 : 0)
  }

  private func play() async throws {
    func wait(_ ms: Int) async throws { try await Task.sleep(for: .milliseconds(ms)) }
    func move(_ seconds: Double, _ change: () -> Void) {
      withAnimation(.smooth(duration: seconds), change)
    }
    var start = TourScene()
    start.rearranged = step == .folder
    start.opening = step == .launch && !reduce
    start.revealed = !start.opening
    if reduce {
      start.query = step == .search ? start.titles[4] : ""
      start.rearranged = step == .organize || step == .folder
      start.folder = step == .folder
      start.expanded = start.folder
      if step == .organize { start.cursor = TourScene.slot(3) }
      scene = start
      return
    }
    if step == .launch {
      scene = start
    } else {
      move(0.32) { scene = start }
    }
    switch step {
    case .launch:
      try await wait(550)
      move(0.82) { scene.revealed = true }
      try await wait(420)
      move(0.35) { scene.opening = false }
    case .search:
      try await wait(550)
      let name = start.titles[4]
      let count = min(5, name.count)
      for part in 1...max(1, count) {
        let text = String(name.prefix((name.count * part + count - 1) / max(count, 1)))
        move(0.28) { scene.query = text }
        try await wait(420)
      }
    case .organize, .folder:
      let arrange = step == .organize
      let origin = TourScene.slot(arrange ? 1 : 3)
      let destination = TourScene.slot(arrange ? 3 : 4)
      try await wait(430)
      scene.cursor = CGPoint(x: origin.x - 58, y: 180)
      move(0.48) { scene.cursor = origin }
      try await wait(520)
      move(0.18) { scene.holding = true }
      try await wait(570)
      move(0.2) { scene.editing = true; scene.lifted = true }
      try await wait(360)
      move(0.55) { scene.cursor = CGPoint(x: (origin.x + destination.x)/2, y: 73) }
      try await wait(420)
      move(0.55) { scene.cursor = destination; scene.rearranged = true }
      try await wait(530)
      if !arrange {
        move(0.18) { scene.drop = true }
        try await wait(340)
      }
      move(0.38) {
        scene.holding = false; scene.lifted = false; scene.cursor = nil
        scene.editing = false; scene.folder = !arrange
      }
      if !arrange {
        try await wait(620)
        move(0.52) { scene.expanded = true }
      }
    default: break
    }
  }
}

private struct TourJiggle: ViewModifier {
  let active: Bool
  let index: Int
  func body(content: Content) -> some View {
    if active {
      TimelineView(.animation(minimumInterval: 1.0 / 30)) { time in
        let angle = sin(time.date.timeIntervalSinceReferenceDate * 33 + Double(index)) * 2.4
        content.rotationEffect(.degrees(angle))
      }
    } else { content }
  }
}

struct FingerPad: View {
  let progress: Double
  var body: some View {
    ZStack {
      RoundedRectangle(cornerRadius: 21).fill(.thinMaterial)
        .stroke(.white.opacity(0.38), lineWidth: 1)
      ForEach(0..<4, id: \.self) { i in
        let p = [CGPoint(x: -50, y: -34), CGPoint(x: 6, y: -47),
                 CGPoint(x: 63, y: -25), CGPoint(x: -68, y: 50)][i]
        Circle().fill(.white.opacity(0.9)).frame(width: 20, height: 20)
          .shadow(color: .black.opacity(0.14), radius: 3)
          .offset(x: p.x * (1 - progress * 0.62), y: p.y * (1 - progress * 0.62))
      }
    }.frame(width: 245, height: 166)
  }
}

struct KeyCaps: View {
  let pressed: Bool
  var body: some View {
    HStack(spacing: 8) {
      ForEach(Integrations.shared.shortcut.keycaps, id: \.self) { label in
        Text(label).font(.system(size: 25, weight: .medium)).lineLimit(1).minimumScaleFactor(0.52)
          .frame(width: label == tr("Space bar") ? 124 : 52, height: 54)
          .background(.regularMaterial, in: .rect(cornerRadius: 12))
          .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.25)))
      }
    }.scaleEffect(pressed ? 0.9 : 1)
  }
}

struct DockPicker: View {
  @ObservedObject var board: Board
  @Environment(\.accessibilityReduceMotion) private var reduce
  private static let icons = ["Mail", "Photos", "Music", "Notes"].map {
    NSWorkspace.shared.icon(forFile: "/System/Applications/\($0).app")
  }
  var body: some View {
    VStack(spacing: 30) {
      HStack(spacing: 3) {
        ForEach(0..<5, id: \.self) { i in
          if i == 2 {
            Image(nsImage: board.iconChoice.image).resizable().frame(width: 78, height: 78)
              .id(board.iconChoice).transition(reduce ? .opacity : .scale(scale: 0.84).combined(with: .opacity))
          } else {
            Image(nsImage: Self.icons[i < 2 ? i : i - 1]).resizable().frame(width: 72, height: 72)
          }
        }
      }.padding(8).glassEffect(.regular, in: .rect(cornerRadius: 28))
        .animation(.smooth(duration: 0.3), value: board.iconChoice).accessibilityHidden(true)
      HStack(spacing: 14) {
        ForEach(RocketIcon.allCases, id: \.self) { icon in
          let selected = icon == board.iconChoice
          Button { board.chooseIcon(icon) } label: {
            VStack(spacing: 4) {
              Image(nsImage: icon.image).resizable().frame(width: 68, height: 68)
              Text(icon.title).font(.callout).lineLimit(2).minimumScaleFactor(0.75).multilineTextAlignment(.center)
            }.frame(width: 105, height: 108).background {
              RoundedRectangle(cornerRadius: 16).fill(.white.opacity(selected ? 0.1 : 0))
                .stroke(selected ? Color.accentColor : .clear, lineWidth: 2)
            }.contentShape(Rectangle())
          }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
        }
      }
    }
  }
}
