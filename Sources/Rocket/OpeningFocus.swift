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
