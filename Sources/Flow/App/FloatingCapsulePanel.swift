import SwiftUI
import FlowCore

@MainActor final class FloatingCapsulePanel: NSPanel {
    var pressed: (() -> Void)?
    var beganDrag: (() -> Void)?
    var moved: ((CGPoint) -> Void)?
    var released: ((CGPoint) -> Void)?
    private var down: CGPoint?
    private var dragging = false

    init(size: CGSize) {
        super.init(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        becomesKeyOnlyIfNeeded = true
        acceptsMouseMovedEvents = true
        animationBehavior = .none
        isReleasedWhenClosed = false
        title = "Flow 悬浮胶囊"
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        let pointer = convertPoint(toScreen: event.locationInWindow)
        switch event.type {
        case .leftMouseDown:
            down = pointer
            dragging = false
            pressed?()
        case .leftMouseDragged:
            guard let down else { break }
            let delta = CGPoint(x: pointer.x - down.x, y: pointer.y - down.y)
            if !dragging, hypot(delta.x, delta.y) > 3 {
                dragging = true
                // Release any pressed SwiftUI button outside its bounds before moving it.
                if let cancel = NSEvent.mouseEvent(with: .leftMouseUp, location: CGPoint(x: -1000, y: -1000),
                        modifierFlags: event.modifierFlags, timestamp: event.timestamp, windowNumber: windowNumber,
                        context: nil, eventNumber: event.eventNumber, clickCount: 1, pressure: 0) {
                    super.sendEvent(cancel)
                }
                beganDrag?()
            }
            if dragging { moved?(delta); return }
        case .leftMouseUp:
            down = nil
            if dragging {
                dragging = false
                released?(pointer)
                return
            }
        default: break
        }
        super.sendEvent(event)
    }
}

@MainActor final class CapsuleHostingView: NSHostingView<FloatingCapsuleView> {
    private var tracking: NSTrackingArea?
    var pointer: ((Bool) -> Void)?
    var hitWidth: CGFloat?
    var capsuleAlignment: () -> CapsuleAlignment = { .trailing }

    override var isOpaque: Bool { false }
    override var needsPanelToBecomeKey: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        // inVisibleRect follows the changing panel. Replacing an entered area
        // during expansion can lose the matching mouseExited event.
        guard tracking == nil else { return }
        let area = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .activeAlways, .mouseEnteredAndExited, .mouseMoved],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) {
        if ownsTrackingEvent(event) { pointer?(inside(event)) }
        super.mouseEntered(with: event)
    }
    override func mouseMoved(with event: NSEvent) { pointer?(inside(event)); super.mouseMoved(with: event) }
    override func mouseExited(with event: NSEvent) {
        if ownsTrackingEvent(event) { pointer?(false) }
        super.mouseExited(with: event)
    }

    private func ownsTrackingEvent(_ event: NSEvent) -> Bool {
        event.trackingArea == nil || event.trackingArea === tracking
    }

    private func inside(_ event: NSEvent) -> Bool {
        containsCapsulePoint(convert(event.locationInWindow, from: nil))
    }

    private func containsCapsulePoint(_ point: CGPoint) -> Bool {
        let slot = CapsulePlacement.paintedBody(in: bounds)
        let size = CGSize(width: min(hitWidth ?? slot.width, slot.width), height: slot.height)
        let rect = CapsulePlacement.alignedFrame(slot, to: size, alignment: capsuleAlignment())
        return NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2).contains(point)
    }
}
