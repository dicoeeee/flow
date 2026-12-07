import SwiftUI

/// The same AppKit view owns the complete pointer sequence, even when the surrounding list scrolls.
struct AllocationPointerInput: NSViewRepresentable {
    let moved: (CGFloat, CGFloat) -> Void
    let released: (CGFloat, CGFloat) -> Void
    let cancelled: () -> Void

    func makeNSView(context: Context) -> TrackView { TrackView() }

    func updateNSView(_ view: TrackView, context: Context) {
        view.moved = moved
        view.released = released
        view.cancelled = cancelled
    }

    final class TrackView: NSView {
        var moved: ((CGFloat, CGFloat) -> Void)?
        var released: ((CGFloat, CGFloat) -> Void)?
        var cancelled: (() -> Void)?
        private var startX: CGFloat?

        override var isOpaque: Bool { false }
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() {
            super.resetCursorRects()
            addCursorRect(bounds, cursor: .resizeLeftRight)
        }

        override func mouseDown(with event: NSEvent) {
            if startX != nil { cancelled?() }
            startX = convert(event.locationInWindow, from: nil).x
        }

        override func mouseDragged(with event: NSEvent) {
            guard let startX else { return }
            moved?(startX, convert(event.locationInWindow, from: nil).x)
        }

        override func mouseUp(with event: NSEvent) {
            guard let startX else { return }
            self.startX = nil
            released?(startX, convert(event.locationInWindow, from: nil).x)
        }

        override func cancelOperation(_ sender: Any?) {
            startX = nil
            cancelled?()
        }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if newWindow == nil { startX = nil }
            super.viewWillMove(toWindow: newWindow)
        }
    }
}
