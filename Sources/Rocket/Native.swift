import AppKit
import Combine
import QuartzCore

extension CGRect {
  init(center p: CGPoint, _ w: CGFloat, _ h: CGFloat) {
    self.init(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h)
  }
  var center: CGPoint { CGPoint(x: midX, y: midY) }
}
func mix(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
extension NSRect {
  func to(_ b: CGRect, _ t: CGFloat) -> CGRect {
    CGRect(
      x: mix(minX, b.minX, t), y: mix(minY, b.minY, t), width: mix(width, b.width, t),
      height: mix(height, b.height, t))
  }
}
@MainActor
class Surface: NSView {
  override var isFlipped: Bool { true }
  var bag = Set<AnyCancellable>()
  var tap: (() -> Void)?
  override init(frame: NSRect = .zero) {
    super.init(frame: frame)
    wantsLayer = true
    clipsToBounds = false
  }
  required init?(coder: NSCoder) { fatalError() }
  override func mouseDown(with event: NSEvent) {
    if let tap { tap() } else { super.mouseDown(with: event) }
  }
  func observe<T: ObservableObject>(_ source: T, action: @escaping () -> Void)
  where T.ObjectWillChangePublisher == ObservableObjectPublisher {
    source.objectWillChange.receive(on: DispatchQueue.main).sink { _ in action() }.store(in: &bag)
  }
  func fill(_ color: NSColor, _ radius: CGFloat = 0) {
    layer?.cornerRadius = radius
    layer?.cornerCurve = .continuous
    layer?.backgroundColor = color.cgColor
  }
}
@MainActor
class ActionButton: NSButton {
  var run: () -> Void = {}
  convenience init(_ title: String, _ action: @escaping () -> Void) {
    self.init(frame: .zero)
    self.title = title
    run = action
    target = self
    self.action = #selector(performClickAction)
    bezelStyle = .rounded
    focusRingType = .none
    sizeToFit()
  }
  @objc func performClickAction() { run() }
  override func hitTest(_ point: NSPoint) -> NSView? {
    !isHidden && alphaValue > 0.01 && frame.contains(point) ? self : nil
  }
}
@MainActor
final class MenuAction: NSMenuItem {
  var run: () -> Void = {}
  convenience init(_ title: String, _ action: @escaping () -> Void) {
    self.init(title: title, action: #selector(call), keyEquivalent: "")
    target = self
    run = action
  }
  @objc func call() { run() }
}
extension NSView {
  @discardableResult func put<T: NSView>(_ v: T, _ rect: NSRect) -> T {
    v.frame = rect
    if v.superview !== self { addSubview(v) }
    return v
  }
  func clearViews() { subviews.forEach { $0.removeFromSuperview() } }
  @discardableResult func label(
    _ text: String, _ frame: NSRect, _ size: CGFloat = 13, _ weight: NSFont.Weight = .regular,
    _ alignment: NSTextAlignment = .center
  ) -> NSTextField {
    let v = NSTextField(labelWithString: text)
    v.font = .systemFont(ofSize: size, weight: weight)
    v.alignment = alignment
    v.lineBreakMode = .byTruncatingTail
    return put(v, frame)
  }
  @discardableResult func button(_ title: String, _ frame: NSRect, _ action: @escaping () -> Void)
    -> ActionButton
  {
    put(ActionButton(title, action), frame)
  }
  @discardableResult func symbol(
    _ name: String, _ help: String, _ frame: NSRect, _ action: @escaping () -> Void
  ) -> ActionButton {
    let btn = button("", frame, action)
    btn.isBordered = false
    btn.image = NSImage(systemSymbolName: name, accessibilityDescription: help)
    btn.toolTip = help
    btn.setAccessibilityLabel(help)
    return btn
  }
  func glass(_ rect: NSRect, _ radius: CGFloat = 20) -> Surface {
    let v = NSGlassEffectView(frame: rect)
    v.cornerRadius = radius
    let body = Surface(frame: v.bounds)
    v.contentView = body
    addSubview(v)
    return body
  }
  func popIn(_ reduce: Bool = false) {
    guard !reduce, let layer else { return }
    let scale = CABasicAnimation(keyPath: "transform.scale")
    scale.fromValue = 0.93
    scale.toValue = 1
    scale.duration = 0.24
    scale.timingFunction = CAMediaTimingFunction(name: .easeOut)
    layer.add(scale, forKey: "pop")
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = 0
    fade.toValue = 1
    fade.duration = 0.16
    layer.add(fade, forKey: "fade")
  }
  func blur(_ value: CGFloat) {
    guard value > 0.01, !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency else {
      if !contentFilters.isEmpty { contentFilters = [] }
      return
    }
    if contentFilters.isEmpty, let filter = CIFilter(name: "CIGaussianBlur") {
      filter.name = "focusBlur"
      filter.setValue(value, forKey: kCIInputRadiusKey)
      contentFilters = [filter]
    } else {
      layer?.setValue(value, forKeyPath: "filters.focusBlur.inputRadius")
    }
  }
  func jiggle(_ on: Bool, _ seed: Int) {
    guard let layer else { return }
    if !on {
      layer.removeAnimation(forKey: "jiggle")
      return
    }
    guard layer.animation(forKey: "jiggle") == nil else { return }
    let a = CABasicAnimation(keyPath: "transform.rotation.z")
    let angle = seed.isMultiple(of: 2) ? 0.029 : -0.029
    a.fromValue = -angle
    a.toValue = angle
    a.duration = 0.115 + Double(seed.magnitude % 5) * 0.006
    a.autoreverses = true
    a.repeatCount = .infinity
    a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
    layer.add(a, forKey: "jiggle")
  }
  func scrollBody(_ rect: CGRect, height: CGFloat) -> Surface {
    let scroll = put(NSScrollView(), rect)
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = false
    let body = Surface(
      frame: NSRect(x: 0, y: 0, width: rect.width, height: max(rect.height, height)))
    scroll.documentView = body
    return body
  }
}
@MainActor final class Motion: NSObject {
  private var link: CADisplayLink?
  private var step: ((CGFloat) -> Void)?
  private var start: CFTimeInterval = 0
  private var duration: Double = 0
  private var frameLimited = false
  private var lastTick: CFTimeInterval?
  func stop() {
    link?.invalidate()
    link = nil
    step = nil
  }
  func run(
    _ seconds: Double, synchronizeWindow: Bool = false, on target: NSScreen? = nil,
    primeOpening: Bool = false, _ update: @escaping (CGFloat) -> Void
  ) {
    stop()
    guard seconds > 0, let screen = target ?? NSScreen.main else {
      update(1)
      return
    }
    start = CACurrentMediaTime()
    duration = seconds
    frameLimited = synchronizeWindow
    // Commit the first frame with the window instead of ordering a transparent
    // window and waiting for the next display link after activation.
    let lead = primeOpening ? min(seconds / 2, 1 / Double(max(60, screen.maximumFramesPerSecond))) : 0
    lastTick = start
    start -= lead
    step = update
    let display = screen.displayLink(target: self, selector: #selector(tick))
    link = display
    display.add(to: .main, forMode: .common)
    update(lead / seconds)
  }
  @objc private func tick() {
    let now = CACurrentMediaTime()
    if frameLimited {
      // Window activation may block for longer than the entire entrance.
      // Start with the first display tick and bound catch-up after a stall.
      start += max(0, now - (lastTick ?? start) - 1.0 / 30)
      lastTick = now
    }
    let fraction = min(1, (now - start) / duration)
    let current = step
    if fraction >= 1 { stop() }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    current?(fraction)
    CATransaction.commit()
  }
  static func ease(_ t: CGFloat) -> CGFloat { 1 - pow(1 - t, 3) }
}
// The 1.5.1 timing curves describe x as elapsed time and y as movement.
// Invert x before sampling y, including when settling a partial pinch.
enum EntranceCurve {
  case open, close, settle, fadeIn, fadeOut
  private var points: (CGFloat, CGFloat, CGFloat, CGFloat) {
    switch self {
    case .open: return (0.18, 0.69, 0.22, 1)
    case .close: return (0.43, 0, 0.8, 0.45)
    case .fadeIn: return (0.2, 0.55, 0.29, 1)
    case .fadeOut: return (0.42, 0, 0.75, 0.55)
    case .settle: return (0, 0, 0.58, 1)
    }
  }

  func progress(_ time: CGFloat) -> CGFloat {
    if time <= 0 { return 0 }
    if time >= 1 { return 1 }
    let points = self.points
    func cubic(_ t: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGFloat {
      let u = 1 - t
      return 3 * u * t * (u * a + t * b) + t * t * t
    }
    var lo: CGFloat = 0
    var hi: CGFloat = 1
    for _ in 0..<18 {
      let mid = (lo + hi) / 2
      if cubic(mid, points.0, points.2) < time { lo = mid } else { hi = mid }
    }
    return cubic((lo + hi) / 2, points.1, points.3)
  }
}
extension Entrance {
  func stop() { motion.stop() }
  func animate(
    window: NSWindow, opening: Bool, reduced: Bool, settling: Bool, completion: @escaping () -> Void
  ) {
    let from = spread
    let target: CGFloat = opening || reduced ? 0 : 1
    let initialAlpha = window.alphaValue
    let movement: EntranceCurve = settling ? .settle : (opening ? .open : .close)
    let fade: EntranceCurve = settling ? .settle : (opening ? .fadeIn : .fadeOut)
    let duration = reduced ? 0.14 : (settling ? 0.19 : (opening ? 0.38 : 0.29))
    motion.run(
      duration, synchronizeWindow: true, on: window.screen,
      primeOpening: opening && !settling && initialAlpha == 0
    ) { [weak self, weak window] t in
      if from != target { self?.spread = mix(from, target, movement.progress(t)) }
      window?.alphaValue = mix(initialAlpha, opening ? 1 : 0, fade.progress(t))
      if t == 1 { completion() }
    }
  }
}
// Keep the field editor in search mode. A generic text field can present
// a system AutoFill panel when the launcher takes keyboard focus.
@MainActor final class AppSearchField: NSSearchField, NSSearchFieldDelegate {
  var changed: ((String) -> Void)?
  convenience init(_ placeholder: String, size: CGFloat = 15) {
    self.init(frame: .zero)
    isBordered = false
    isBezeled = false
    drawsBackground = false
    focusRingType = .none
    font = .systemFont(ofSize: size)
    placeholderString = placeholder
    setAccessibilityLabel(placeholder)
    isAutomaticTextCompletionEnabled = false
    allowsWritingTools = false
    maximumRecents = 0
    searchMenuTemplate = nil
    sendsSearchStringImmediately = true
    if let cell = cell as? NSSearchFieldCell {
      cell.searchButtonCell = nil
      cell.cancelButtonCell = nil
    }
    delegate = self
  }
  func controlTextDidChange(_ obj: Notification) { changed?(stringValue) }
}

@MainActor final class Input: NSTextField, NSTextFieldDelegate {
  var began: (() -> Void)?
  var changed: ((String) -> Void)?
  var commit: ((String) -> Void)?
  convenience init(_ placeholder: String, size: CGFloat = 15) {
    self.init(frame: .zero)
    isBordered = false
    isAutomaticTextCompletionEnabled = false
    drawsBackground = false
    focusRingType = .none
    font = .systemFont(ofSize: size)
    placeholderString = placeholder
    setAccessibilityLabel(placeholder)
    delegate = self
  }
  func controlTextDidBeginEditing(_ obj: Notification) { began?() }
  func controlTextDidChange(_ obj: Notification) { changed?(stringValue) }
  func controlTextDidEndEditing(_ obj: Notification) { commit?(stringValue) }
  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    if selector == #selector(NSResponder.insertNewline(_:)), let commit {
      commit(stringValue)
      return true
    }
    return false
  }
}

@MainActor final class Picker: NSPopUpButton {
  var choose: ((Int) -> Void)?
  convenience init(_ items: [String], _ index: Int, _ select: @escaping (Int) -> Void) {
    self.init(frame: .zero, pullsDown: false)
    for title in items { menu?.addItem(withTitle: title, action: nil, keyEquivalent: "") }
    selectItem(at: max(index, 0))
    choose = select
    target = self
    action = #selector(picked)
  }
  @objc func picked() { choose?(indexOfSelectedItem) }
}
@MainActor final class Toggle: NSSwitch {
  var change: ((Bool) -> Void)?
  convenience init(_ on: Bool, _ run: @escaping (Bool) -> Void) {
    self.init(frame: .zero)
    state = on ? .on : .off
    change = run
    target = self
    action = #selector(toggled)
    sizeToFit()
  }
  @objc func toggled() { change?(state == .on) }
}
@MainActor final class RangeControl: NSSlider {
  var change: ((Double) -> Void)?
  convenience init(_ value: Double, _ range: ClosedRange<Double>, _ run: @escaping (Double) -> Void)
  {
    self.init(frame: .zero)
    minValue = range.lowerBound
    maxValue = range.upperBound
    doubleValue = value
    isContinuous = false
    change = run
    target = self
    action = #selector(changed)
  }
  @objc func changed() { change?(doubleValue) }
}
