import CoreServices
import Foundation

// Directory events include nested installers and moves within Applications.
// Keep the stream on the main queue and invalidate it with its owner.
@MainActor final class ApplicationMonitor {
  private var stream: FSEventStreamRef?
  private let changed: () -> Void

  init?(paths: [String], since: FSEventStreamEventId, changed: @escaping () -> Void) {
    self.changed = changed
    var context = FSEventStreamContext(
      version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
      retain: nil, release: nil, copyDescription: nil)
    guard
      let events = FSEventStreamCreate(
        nil,
        { _, info, count, _, flags, _ in
          guard let info,
            (0..<count).contains(where: {
              flags[$0] & FSEventStreamEventFlags(kFSEventStreamEventFlagHistoryDone) == 0
            })
          else { return }
          MainActor.assumeIsolated {
            Unmanaged<ApplicationMonitor>.fromOpaque(info).takeUnretainedValue().changed()
          }
        }, &context, paths as CFArray, since, 0.12,
        FSEventStreamCreateFlags(kFSEventStreamCreateFlagNoDefer))
    else { return nil }
    FSEventStreamSetDispatchQueue(events, .main)
    guard FSEventStreamStart(events) else {
      FSEventStreamInvalidate(events)
      FSEventStreamRelease(events)
      return nil
    }
    stream = events
  }

  deinit {
    if let stream {
      FSEventStreamStop(stream)
      FSEventStreamInvalidate(stream)
      FSEventStreamRelease(stream)
    }
  }
}
