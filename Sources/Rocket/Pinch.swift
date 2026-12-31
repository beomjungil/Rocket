import AppKit

// No touch history is retained. Compare the RMS radius of contacts around their centroid.
struct Pinch {
  enum Event: Equatable {
    case began(inward: Bool)
    case progress(Double)
    case ended(commit: Bool)
  }
  private var initial = 0.0, last = 0.0, speed = 0.0, time = 0.0
  private var count = 0
  private var direction = 0.0
  private var released = false
  mutating func feed(_ points: [CGPoint], at now: Double = ProcessInfo.processInfo.systemUptime)
    -> Event?
  {
    guard (4...5).contains(points.count) else {
      let wasTracking = direction != 0
      let projected = last + (now - time < 0.075 ? max(-0.18, min(0.18, speed * 0.055)) : 0)
      let complete = last > 0.12 && projected >= 0.48
      if points.count <= 2 {
        self = Pinch()
      } else {
        released = wasTracking || released
        direction = 0
        initial = 0
      }
      return wasTracking ? .ended(commit: complete) : nil
    }
    guard !released else { return nil }
    let n = Double(points.count)
    let x = points.reduce(0.0) { $0 + $1.x } / n
    let y = points.reduce(0.0) { $0 + $1.y } / n
    let radius = sqrt(
      points.reduce(0.0) { v, p in
        let dx = p.x - x
        let dy = p.y - y
        return v + dx * dx + dy * dy
      } / n)
    guard radius.isFinite, radius > 0.01 else { return nil }
    if count != points.count && direction != 0 { return nil }
    if initial == 0 || count != points.count {
      count = points.count
      initial = radius
      time = now
      return nil
    }
    let threshold = max(0.006, min(0.013, initial * 0.045))
    let distance = initial - radius
    if direction == 0 {
      guard abs(distance) > threshold else { return nil }
      direction = distance > 0 ? 1 : -1
      time = now
      return .began(inward: direction > 0)
    }
    let travel = max(0.055, min(0.16, initial * (direction > 0 ? 0.48 : 0.8)))
    let fraction = max(0, min(1, (distance * direction - threshold) / travel))
    guard abs(fraction - last) > 0.001 || (fraction != last && (fraction == 0 || fraction == 1))
    else { return nil }
    let dt = now - time
    speed = dt > 0 && dt < 0.08 ? speed * 0.55 + 0.45 * (fraction - last) / max(0.004, dt) : 0
    last = fraction
    time = now
    return .progress(fraction)
  }
}
private typealias Frame =
  @convention(c) (UnsafeRawPointer, UnsafeRawPointer?, Int32, Double, Int32) -> Void
private let callback: Frame = { device, buffer, n, _, _ in
  var points = [CGPoint]()
  if let buffer, n > 0, n <= 16 {
    for i in 0..<Int(n) {
      let touch = buffer.advanced(by: i * 96)
      let phase = touch.loadUnaligned(fromByteOffset: 20, as: Int32.self)
      guard phase == 3 || phase == 4 else { continue }
      let x = touch.loadUnaligned(fromByteOffset: 32, as: Float.self)
      let y = touch.loadUnaligned(fromByteOffset: 36, as: Float.self)
      guard (0...1).contains(x), (0...1).contains(y) else { continue }
      points.append(CGPoint(x: Double(x), y: Double(y) * 0.67))
    }
  }
  Trackpad.shared.receive(UInt(bitPattern: device), points)
}
final class Trackpad {
  static let shared = Trackpad()
  private var detectors = [UInt: Pinch]()
  private let lock = NSLock()
  private var devices: NSArray?
  private let handle = dlopen(
    "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
  private var updates = [UInt: Double]()
  func receive(_ id: UInt, _ points: [CGPoint]) {
    lock.lock()
    let result = detectors[id, default: Pinch()].feed(points)
    defer { lock.unlock() }
    guard let result else { return }
    if case .progress(let value) = result {
      // Coalesce pending touch frames while the main thread is laying out the first page.
      if updates.updateValue(value, forKey: id) != nil { return }
      DispatchQueue.main.async {
        self.lock.lock()
        let current = self.updates.removeValue(forKey: id)
        self.lock.unlock()
        if let current { (NSApp.delegate as? Controller)?.pinch(.progress(current), device: id) }
      }
    } else {
      DispatchQueue.main.async { (NSApp.delegate as? Controller)?.pinch(result, device: id) }
    }
  }
  func start() -> Int {
    guard devices == nil, let handle,
      let list = dlsym(handle, "MTDeviceCreateList"),
      let register = dlsym(handle, "MTRegisterContactFrameCallback"),
      let start = dlsym(handle, "MTDeviceStart")
    else { return devices?.count ?? 0 }
    guard
      let items = unsafeBitCast(list, to: (@convention(c) () -> Unmanaged<NSArray>?).self)()?
        .takeRetainedValue()
    else { return 0 }
    devices = items
    var active = 0
    for item in items {
      let d = Unmanaged.passUnretained(item as AnyObject).toOpaque()
      unsafeBitCast(register, to: (@convention(c) (UnsafeMutableRawPointer, Frame) -> Void).self)(
        d, callback)
      if unsafeBitCast(start, to: (@convention(c) (UnsafeMutableRawPointer, Int32) -> Int32).self)(
        d, 0) == 0
      {
        active += 1
      }
    }
    return active
  }
}
