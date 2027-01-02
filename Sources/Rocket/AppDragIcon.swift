import SwiftUI

// Both destinations expect a file URL. Dragging an NSImage would export a picture.
struct AppDragIcon: NSViewRepresentable {
  let icon: RocketIcon

  func makeNSView(context: Context) -> DragSource {
    let view = DragSource()
    view.imageScaling = .scaleProportionallyUpOrDown
    view.imageAlignment = .alignCenter
    view.clipsToBounds = true
    view.setAccessibilityLabel("Rocket.app")
    view.setAccessibilityElement(true)
    return view
  }

  func sizeThatFits(_ proposal: ProposedViewSize, nsView: DragSource, context: Context) -> CGSize? {
    proposal.replacingUnspecifiedDimensions(by: CGSize(width: 44, height: 44))
  }

  func updateNSView(_ view: DragSource, context: Context) {
    view.image = icon.image
  }

  final class DragSource: NSImageView, NSDraggingSource {
    private var down: NSEvent?
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
      super.resetCursorRects()
      addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
      down = event
      alphaValue = 0.74
    }

    override func mouseUp(with event: NSEvent) {
      down = nil
      alphaValue = 1
    }

    override func mouseDragged(with event: NSEvent) {
      guard let start = down?.locationInWindow, let image else { return }
      let point = event.locationInWindow
      guard hypot(point.x - start.x, point.y - start.y) >= 3 else { return }
      down = nil
      let item = NSDraggingItem(pasteboardWriter: Bundle.main.bundleURL as NSURL)
      let center = convert(point, from: nil)
      let size = min(76, bounds.width)
      item.setDraggingFrame(NSRect(x: center.x - size/2, y: center.y - size/2,
                                   width: size, height: size), contents: image)
      beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext)
      -> NSDragOperation {
      context == .outsideApplication ? [.copy, .link, .generic] : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint,
                         operation: NSDragOperation) {
      alphaValue = 1
    }
  }
}

enum DockEdge: String {
  case bottom, left, right
  func contains(_ point: CGPoint, in size: CGSize) -> Bool {
    switch self {
    case .left: point.x <= 34
    case .right: point.x >= size.width - 34
    case .bottom: point.y <= 34
    }
  }
}

// Option-drag hands a copy to Finder. An ordinary drag still targets the Dock edge.
// The Dock decides whether to accept the URL. Rocket never edits Dock preferences.
extension Controller: NSDraggingSource {
  func transferToDock(_ event: NSEvent) -> Bool {
    guard event.window === panel, b.visible, let tile = b.drag, !tile.folder,
          b.marked.count <= 1, let view = panel.contentView else { return false }
    let point = event.locationInWindow
    let copyToFinder = event.modifierFlags.contains(.option)
    guard copyToFinder || dockEdge.contains(point, in: panel.frame.size) else { return false }
    let item = NSDraggingItem(pasteboardWriter: URL(fileURLWithPath: tile.id) as NSURL)
    let center = view.convert(point, from: nil)
    item.setDraggingFrame(NSRect(x: center.x - 36, y: center.y - 36, width: 72, height: 72),
                          contents: b.library.icon(tile.id))
    b.drag = nil
    b.target = nil
    finderCopy = copyToFinder
    dockSession = true
    let session = view.beginDraggingSession(with: [item], event: event, source: self)
    session.animatesToStartingPositionsOnCancelOrFail = false
    NSApp.presentationOptions = []
    panel.ignoresMouseEvents = true
    panel.level = .normal
    NSAnimationContext.runAnimationGroup { context in
      context.duration = b.reduce ? 0.1 : 0.2
      panel.animator().alphaValue = 0
    }
    return true
  }

  func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext)
    -> NSDragOperation {
    context == .outsideApplication ? (finderCopy ? .copy : [.link, .copy, .generic]) : []
  }

  func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
    dockSession = false
    panel.ignoresMouseEvents = false
    panel.level = Self.overlayLevel
    if operation.isEmpty && NSApp.isActive && b.visible {
      NSApp.presentationOptions = [.hideDock, .hideMenuBar]
      panel.animator().alphaValue = 1
    } else {
      dismiss()
    }
  }
}
