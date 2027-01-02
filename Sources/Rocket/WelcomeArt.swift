import AppKit

// One set of views stays mounted from the pinch through the folder opening.
// Positions are in a 560 x 280 point demonstration, independent of the user's layout.
struct TourScene {
  static let names = [
    "Mail", "Photos", "Notes", "Music", "Maps",
    "Books", "Clock", "Calculator", "Reminders", "Podcasts",
  ]
  let titles = names.map {
    RocketLanguage.current.localizedString(
      forKey: "demo." + $0, value: $0, table: nil)
  }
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

@MainActor final class TourGrid: Surface {
  init(_ step: WelcomeStep, _ track: Bool, _ motion: Motion) {
    super.init(frame: CGRect(x: 0, y: 0, width: 560, height: 280))
    var scene = TourScene()
    let search = glass(CGRect(x: 175, y: 6, width: 210, height: 34), 17)
    let text = search.label(tr("Search"), search.bounds.insetBy(dx: 12, dy: 8))
    let plate = NSGlassEffectView()
    addSubview(plate)
    let icons = TourScene.names.enumerated().map { i, name in
      let item = put(Surface(), CGRect(center: TourScene.slot(i), 94, 86))
      item.put(
        NSImageView(
          image: NSWorkspace.shared.icon(forFile: "/System/Applications/" + name + ".app")),
        CGRect(x: 15, y: 0, width: 64, height: 64)
      ).imageScaling = .scaleProportionallyUpOrDown
      item.label(scene.titles[i], CGRect(x: 0, y: 66, width: 94, height: 18), 11)
      return item
    }
    let cursor = put(
      NSImageView(image: NSCursor.arrow.image), CGRect(x: 0, y: 0, width: 24, height: 30))
    let groupTitle = label(
      tr("Travel", "여행"), CGRect(x: 330, y: 139, width: 100, height: 20), 12, .medium)
    let prompt = put(Surface(), bounds)
    prompt.isHidden = step != .launch
    let fingers = [
      CGPoint(x: -50, y: -34), CGPoint(x: 6, y: -47), CGPoint(x: 63, y: -25),
      CGPoint(x: -68, y: 50),
    ]
    var dots = [Surface]()
    if step == .launch && track {
      let pad = prompt.glass(CGRect(center: bounds.center, 245, 166), 18)
      for _ in fingers {
        let dot = pad.put(Surface(), .zero)
        dot.fill(.white.withAlphaComponent(0.9), 10)
        dots.append(dot)
      }
    } else if step == .launch {
      let keys = Integrations.shared.shortcut.keycaps
      let widths: [CGFloat] = keys.map { $0 == tr("Space bar") ? 124 : 52 }
      var x = (bounds.width - widths.reduce(0, +) - CGFloat(keys.count - 1) * 8) / 2
      for (i, key) in keys.enumerated() {
        let cap = prompt.glass(CGRect(x: x, y: 113, width: widths[i], height: 54), 12)
        cap.label(
          key, CGRect(x: 1, y: 12, width: widths[i] - 2, height: 32), key.count > 5 ? 18 : 25,
          .medium)
        x += widths[i] + 8
      }
    }
    let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    motion.run(reduce ? 0 : 4) { [weak self] fraction in
      guard self != nil else { return }
      let time = fraction * 4
      let reveal: CGFloat = step == .launch ? Motion.ease(max(0, min(1, (time - 0.55) / 0.82))) : 1
      prompt.alphaValue = 1 - min(1, max(0, (time - 0.97) / 0.35))
      search.alphaValue = reveal
      for (i, dot) in dots.enumerated() {
        let k = 1 - reveal * 0.62
        dot.frame = CGRect(
          center: CGPoint(x: 122.5 + fingers[i].x * k, y: 83 + fingers[i].y * k), 20, 20)
      }
      let holding = step == .organize || step == .folder
      let factor = Motion.ease(min(1, max(0, (time - 0.7) / 0.85)))
      let expand = Motion.ease(min(1, max(0, (time - 2.4) / 0.6)))
      scene.folder = step == .folder && time > 1.55
      scene.rearranged = step == .folder || (step == .organize && time > 1.55)
      scene.lifted = holding && time < 1.55
      let from = TourScene.slot(step == .folder ? 3 : 1)
      let to = TourScene.slot(step == .folder ? 4 : 3)
      scene.cursor = CGPoint(x: mix(from.x, to.x, factor), y: from.y - 18 * sin(.pi * factor))
      cursor.isHidden = !holding || time > 1.6
      cursor.frame.origin = CGPoint(x: scene.cursor!.x + 12, y: scene.cursor!.y)
      groupTitle.isHidden = !scene.folder || expand > 0.01
      plate.isHidden = !scene.folder
      plate.frame = CGRect(center: CGPoint(x: 380, y: 97), 64, 64).to(
        CGRect(x: 145, y: 86, width: 270, height: 150), expand)
      plate.cornerRadius = 16 + expand * 12
      if step == .search {
        scene.query = String(scene.titles[4].prefix(Int(time * 2)))
        text.stringValue = scene.query.isEmpty ? tr("Search") : scene.query
      }
      for (i, v) in icons.enumerated() {
        let inside = scene.folder && (i == 1 || i == 4)
        let pos = scene.position(i)
        let p =
          inside
          ? CGPoint(x: mix(pos.x, i == 1 ? 228 : 332, expand), y: mix(pos.y, 157, expand)) : pos
        v.frame = CGRect(center: p, 94, 86)
        let k = inside ? mix(0.33, 1, expand) : 1
        v.subviews[0].frame = CGRect(center: CGPoint(x: 47, y: 32), 64 * k, 64 * k)
        v.subviews[1].alphaValue = k < 1 ? 0 : 1
        let visible =
          scene.query.isEmpty || scene.titles[i].lowercased().contains(scene.query.lowercased())
        v.alphaValue = visible ? (reveal) : 0
        if holding { v.jiggle(!reduce && time > 0.45 && time < 1.65, i) }
        if scene.folder && !inside { v.blur(expand * 8) }
      }
    }
  }
  required init?(coder: NSCoder) { fatalError() }
}
