import AppKit
import FlowCore
import SwiftUI

@MainActor final class FloatingCapsuleController {
    private let store: FlowStore
    private let panel: FloatingCapsulePanel
    private let interaction = CapsuleInteraction()
    private var compactSize = CGSize(width: 96, height: CapsuleSurfaceLayout.height)
    private var pressFrame = CGRect.zero
    private var snap: Task<Void, Never>?
    private var pendingSize: (CGSize, CapsuleWindowFit)?

    private var bodyFrame: CGRect { CapsulePlacement.paintedBody(in: panel.frame) }

    init(store: FlowStore, openPanel: @escaping () -> Void) {
        self.store = store
        panel = FloatingCapsulePanel(size: CapsulePlacement.window(around: CGRect(origin: .zero, size: compactSize)).size)
        let root = FloatingCapsuleView(store: store, interaction: interaction, expand: openPanel,
            resized: { [weak self] size, fit in self?.scheduleResize(to: size, fit: fit) },
            didHide: { [weak self] in
                guard let self, !self.store.isCapsuleVisible else { return }
                self.panel.orderOut(nil)
            })
        let host = CapsuleHostingView(rootView: root)
        host.sizingOptions = []
        host.capsuleAlignment = { [weak self] in self?.interaction.alignment ?? .trailing }
        host.pointer = { [weak self] inside in self?.interaction.pointer(inside: inside) }
        panel.contentView = host
        panel.pressed = { [weak self] in
            guard let self else { return }
            self.snap?.cancel()
            self.snap = nil
            self.pressFrame = self.bodyFrame
        }
        panel.beganDrag = { [weak self] in
            self?.interaction.dragging = true
            self?.interaction.clearHover()
        }
        panel.moved = { [weak self] in self?.drag(delta: $0) }
        panel.released = { [weak self] point in self?.endDrag(at: point) }
        observeVisibility()
    }

    private var displays: [DisplayArea] {
        NSScreen.screens.compactMap { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            return DisplayArea(id: id.uint32Value, visibleFrame: screen.visibleFrame)
        }
    }

    private func area(for frame: CGRect) -> DisplayArea? {
        CapsulePlacement.nearestDisplay(to: frame, in: displays)
    }

    private func observeVisibility() {
        let visible = withObservationTracking { store.isCapsuleVisible } onChange: { [weak self] in
            Task { @MainActor in self?.observeVisibility() }
        }
        guard visible != interaction.presented else { return }
        if visible {
            if !panel.isVisible { restorePosition() }
            panel.orderFrontRegardless()
            interaction.presented = true
        } else {
            snap?.cancel()
            interaction.clearHover()
            interaction.presented = false
        }
    }

    func restorePosition() {
        snap?.cancel()
        interaction.clearHover()
        guard let placement = CapsulePlacement.restoredPlacement(anchor: store.settings.capsuleAnchor,
                                                                 size: compactSize, displays: displays) else { return }
        interaction.sideDocked = placement.sideDocked
        panel.setFrame(CapsulePlacement.window(around: placement.frame), display: false)
        updateAlignment(placement.frame, in: placement.display)
    }

    private func updateAlignment(_ frame: CGRect, in display: DisplayArea) {
        interaction.availableWidth = display.visibleFrame.width
        interaction.alignment = CapsulePlacement.expansionAlignment(capsuleCenterX: frame.midX,
                                                                     visibleFrame: display.visibleFrame)
    }

    // Geometry callbacks run inside SwiftUI layout. Move the WindowServer resize
    // to the next main-loop turn to avoid re-entering NSHostingView layout.
    private func scheduleResize(to size: CGSize, fit: CapsuleWindowFit) {
        if fit == .painted {
            (panel.contentView as? CapsuleHostingView)?.hitWidth = size.width
            return
        }
        let scheduled = pendingSize != nil
        pendingSize = (size, fit)
        guard !scheduled else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, let latest = self.pendingSize else { return }
            self.pendingSize = nil
            self.resize(to: latest.0, fit: latest.1)
        }
    }

    private func resize(to size: CGSize, fit: CapsuleWindowFit) {
        let size = CapsulePlacement.roundedSize(size)
        guard size.width > 0, size.height > 0 else { return }
        if !interaction.hovered { compactSize = size }
        let frame = bodyFrame
        guard frame.size != size, let display = area(for: frame) else { return }
        if fit == .reserve && size.width < frame.width { return }
        let next = interaction.dragging
            ? CapsulePlacement.alignedFrame(frame, to: size, alignment: interaction.alignment)
            : CapsulePlacement.resizedFrame(frame, to: size, alignment: interaction.alignment, in: display.visibleFrame)
        panel.setFrame(CapsulePlacement.window(around: next), display: true)
    }

    private func drag(delta: CGPoint) {
        move(anchoring: CapsulePlacement.translated(pressFrame, by: delta), to: interaction.alignment)
    }

    private func move(anchoring frame: CGRect, to alignment: CapsuleAlignment) {
        let fitted = CapsulePlacement.alignedFrame(frame, to: bodyFrame.size, alignment: alignment)
        panel.setFrameOrigin(CapsulePlacement.window(around: fitted).origin)
    }

    private func endDrag(at pointer: CGPoint) {
        interaction.dragging = false
        let frame = bodyFrame
        guard let display = CapsulePlacement.nearestDisplay(to: pointer, in: displays) else { return }
        updateAlignment(frame, in: display)
        let alignment = interaction.alignment
        interaction.sideDocked = CapsulePlacement.isAtSide(frame, in: display.visibleFrame)
        let target = CapsulePlacement.clampedAndSnappedOrigin(currentOrigin: frame.origin, capsuleSize: frame.size,
                                                               visibleFrame: display.visibleFrame)
        let destination = CGRect(origin: target, size: frame.size)
        store.rememberAnchor(CapsulePlacement.anchor(for: destination, in: display))
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard !reduced, target != frame.origin else { move(anchoring: destination, to: alignment); return }
        let start = ProcessInfo.processInfo.systemUptime
        let fps = max(1, panel.screen?.maximumFramesPerSecond ?? 60)
        snap?.cancel()
        snap = Task { [weak self] in
            while !Task.isCancelled, let self {
                let elapsed = ProcessInfo.processInfo.systemUptime - start
                let fraction = FlowMotion.snapFraction(elapsed: elapsed, reduceMotion: reduced)
                // The title can fold during this snap. Anchor the live width to the same edge.
                self.move(anchoring: CapsulePlacement.interpolated(frame, toward: target, fraction: fraction), to: alignment)
                if elapsed >= FlowMotion.surfaceResponse { return }
                do { try await Task.sleep(for: .seconds(1 / Double(fps))) } catch { return }
            }
        }
    }
}
