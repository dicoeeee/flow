import SwiftUI

/// The render server animates one cached layer. The SwiftUI view tree and the
/// window's size do not participate in the breath cycle.
struct BreathingHalo: NSViewRepresentable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    func makeNSView(context: Context) -> HaloLayerView { HaloLayerView() }

    func updateNSView(_ view: HaloLayerView, context: Context) {
        let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        appearance?.performAsCurrentDrawingAppearance {
            view.configure(tint: NSColor(FlowTheme.flowAccent).cgColor, reduced: reduceMotion)
        }
    }

    static func dismantleNSView(_ view: HaloLayerView, coordinator: Void) { view.stop() }
}

final class HaloLayerView: NSView {
    private let glow = CALayer()
    private let strokes = [CAShapeLayer(), CAShapeLayer(), CAShapeLayer()]
    private let widths: [CGFloat] = [6, 3, 1.5]
    private let strengths: [Float] = [0.15, 0.38, 1]

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        setAccessibilityElement(false)
        glow.shouldRasterize = true
        for (index, stroke) in strokes.enumerated() {
            stroke.fillColor = nil
            stroke.lineWidth = widths[index]
            stroke.opacity = strengths[index]
            glow.addSublayer(stroke)
        }
        layer?.addSublayer(glow)
    }

    required init?(coder: NSCoder) { nil }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glow.frame = bounds
        glow.rasterizationScale = window?.backingScaleFactor ?? 1
        for (width, stroke) in zip(widths, strokes) {
            let rect = glow.bounds.insetBy(dx: width / 2, dy: width / 2)
            guard rect.height > 0 && rect.width > 0 else { continue }
            stroke.frame = glow.bounds
            stroke.path = CGPath(roundedRect: rect, cornerWidth: rect.height / 2, cornerHeight: rect.height / 2,
                                 transform: nil)
        }
        CATransaction.commit()
    }

    func configure(tint: CGColor, reduced: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for stroke in strokes where stroke.strokeColor != tint { stroke.strokeColor = tint }
        if reduced {
            stop()
            glow.opacity = 0.4
        } else if glow.animation(forKey: "breath") == nil {
            glow.opacity = 0.22
            if let pulse = FlowMotion.breathe(reduceMotion: reduced) { glow.add(pulse, forKey: "breath") }
        }
        CATransaction.commit()
    }

    func stop() { glow.removeAnimation(forKey: "breath") }
}
