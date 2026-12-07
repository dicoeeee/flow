import SwiftUI

/// Only changed glyphs roll. Each glyph is clipped and composited by the render server,
/// so the material capsule, controls and halo do not redraw at display refresh rate.
struct CapsuleDigits: NSViewRepresentable {
    let text: String
    let overtime: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    func makeNSView(context: Context) -> GlyphStrip { GlyphStrip() }

    func updateNSView(_ view: GlyphStrip, context: Context) {
        let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        appearance?.performAsCurrentDrawingAppearance {
            view.display(text, tint: NSColor.labelColor.cgColor, overtime: overtime, reduced: reduceMotion)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: GlyphStrip, context: Context) -> CGSize? {
        GlyphStrip.size(for: text)
    }
}

final class GlyphStrip: NSView {
    private static let font: NSFont = {
        let mono = NSFont.monospacedDigitSystemFont(ofSize: 17, weight: .medium)
        return mono.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 17) } ?? mono
    }()
    private static let widths = Dictionary(uniqueKeysWithValues: "0123456789+:".map {
        ($0, ceil((String($0) as NSString).size(withAttributes: [.font: font]).width))
    })
    private var glyphs: [CATextLayer] = []
    private var previous = ""

    static func size(for text: String) -> CGSize {
        CGSize(width: text.reduce(CGFloat(0)) { $0 + (widths[$1] ?? 10) }, height: 22)
    }

    private func addGlyph() {
        let cell = CALayer()
        cell.masksToBounds = true
        let glyph = CATextLayer()
        glyph.font = Self.font
        glyph.fontSize = Self.font.pointSize
        glyph.alignmentMode = .center
        cell.addSublayer(glyph)
        layer?.addSublayer(cell)
        glyphs.append(glyph)
    }

    func display(_ text: String, tint: CGColor, overtime: Bool, reduced: Bool) {
        wantsLayer = true
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let canRoll = previous.count == text.count && previous.hasPrefix("+") == overtime
        while glyphs.count < text.count { addGlyph() }
        while glyphs.count > text.count { glyphs.removeLast().superlayer?.removeFromSuperlayer() }
        var x: CGFloat = 0
        for (i, character) in text.enumerated() {
            let glyph = glyphs[i]
            let width = Self.widths[character] ?? 10
            glyph.superlayer?.frame = CGRect(x: x, y: 0, width: width, height: 22)
            glyph.frame = CGRect(x: 0, y: 0, width: width, height: 21)
            glyph.contentsScale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
            glyph.foregroundColor = tint
            let string = String(character)
            if reduced { glyph.removeAnimation(forKey: "roll") }
            if glyph.string as? String != string {
                if canRoll, let animation = FlowMotion.glyphRoll(overtime: overtime, reduceMotion: reduced) {
                    glyph.add(animation, forKey: "roll")
                }
                glyph.string = string
            }
            x += width
        }
        previous = text
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityValue(text)
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
