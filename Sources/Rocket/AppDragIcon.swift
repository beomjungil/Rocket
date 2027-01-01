import SwiftUI

// Both destinations expect a file URL. Dragging an NSImage would export a picture.
struct AppDragIcon: NSViewRepresentable {
  let icon: RocketIcon

  func makeNSView(context: Context) -> DragSource {
    let view = DragSource()
    view.imageScaling = .scaleProportionallyUpOrDown
    view.setAccessibilityLabel("Rocket.app")
    view.setAccessibilityElement(true)
    return view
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
