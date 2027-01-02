import AppKit

// Capture counts only. A later click or key press means the user may have
// deliberately switched away, even before the opening animation finishes.
struct OpeningFocus {
  static func inputCount() -> UInt64 {
    let types: [CGEventType] = [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown]
    return types.reduce(0) {
      $0 + UInt64(CGEventSource.counterForEventType(.combinedSessionState, eventType: $1))
    }
  }

  let initialInput: UInt64
  private var retried = false

  init(initialInput: UInt64 = inputCount()) {
    self.initialInput = initialInput
  }

  mutating func claimRetry(input: UInt64) -> Bool {
    guard !retried, initialInput == input else { return false }
    retried = true
    return true
  }
}

// A single Dock click may deliver a global mouse down, an activation change,
// and a reopen request. Consume the click once, in whichever order they arrive.
struct CompactClick {
  private var lastDown: UInt32?
  private var handledAt: TimeInterval = 0

  static var count: UInt32 {
    CGEventSource.counterForEventType(.combinedSessionState, eventType: .leftMouseDown)
  }

  mutating func mark(
    _ count: UInt32 = Self.count, now: TimeInterval = ProcessInfo.processInfo.systemUptime
  ) {
    lastDown = count
    handledAt = now
  }

  func alreadyHandled(
    _ count: UInt32 = Self.count, now: TimeInterval = ProcessInfo.processInfo.systemUptime
  ) -> Bool {
    lastDown == count && now - handledAt < 0.8
  }
}
