import SwiftUI
import FlowCore

enum FlowTheme {
    static let focusAccent = color(light: 0x4F6FE8, dark: 0x7A98FF)
    static let flowAccent = color(light: 0xD98A1C, dark: 0xF4B852)
    static let breakAccent = color(light: 0x2E9A74, dark: 0x4EC99B)
    static let destructiveTint = color(light: 0xD9534F, dark: 0xF06E6A)
    static let pausedAccent = Color(nsColor: .secondaryLabelColor)

    static let panelBackground = color(light: 0xF4F5F7, dark: 0x252629)
    static let panelSecondaryText = Color(nsColor: .labelColor).opacity(0.78)
    static let focusButtonFill = color(light: 0x435FCD, dark: 0x485FC2)
    static let panelLinkText = color(light: 0x3048A9, dark: 0xACC3FF)
    static let panelOvertimeText = color(light: 0x824B08, dark: 0xF4B852)
    static let panelSuccessText = color(light: 0x236145, dark: 0x72D7AC)
    static let panelErrorText = color(light: 0x973A38, dark: 0xFFAAA4)

    static func accent(_ phase: FlowPhase) -> Color {
        switch phase {
        case .idle, .focusing: focusAccent
        case .flowOvertime: flowAccent
        case .breaking, .breakCompleted: breakAccent
        case .paused: pausedAccent
        }
    }

    static func taskColor(_ color: ListColor?, title: String) -> Color {
        if let color { return Color(red: color.red, green: color.green, blue: color.blue) }
        let palette = [focusAccent, breakAccent, flowAccent, Color.purple, Color.teal]
        let index = title.utf8.reduce(0) { ($0 * 31 + Int($1)) % palette.count }
        return palette[index]
    }

    static func color(light: Int, dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: Double((hex >> 16) & 255) / 255,
                           green: Double((hex >> 8) & 255) / 255,
                           blue: Double(hex & 255) / 255, alpha: 1)
        })
    }
}

enum FlowMotion {
    static let hoverExit: Duration = .milliseconds(120)
    static let copyFeedback: Duration = .milliseconds(1800)
    static let confirmWindow: Duration = .seconds(3)
    static let loadingDelay: Duration = .milliseconds(150)
    static let surfaceResponse: Double = 0.42
    static let surfaceDamping: Double = 0.88
    static let dragScale: CGFloat = 1.02
    static let entryOffset: CGFloat = -6

    static func tactile(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.22, dampingFraction: 0.82)
    }

    static func morph(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.16) : .spring(response: 0.34, dampingFraction: 0.86)
    }

    static func surface(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.18) : .spring(response: surfaceResponse, dampingFraction: surfaceDamping)
    }

    private static let digitDuration = 0.26

    static func digit(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .snappy(duration: digitDuration, extraBounce: 0)
    }

    static func glyphRoll(overtime: Bool, reduceMotion: Bool) -> CATransition? {
        guard !reduceMotion else { return nil }
        let animation = CATransition()
        animation.type = .push
        animation.subtype = overtime ? .fromBottom : .fromTop
        animation.duration = digitDuration
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        return animation
    }

    static func breathe(reduceMotion: Bool) -> CABasicAnimation? {
        guard !reduceMotion else { return nil }
        let pulse = CABasicAnimation(keyPath: "opacity")
        pulse.fromValue = 0.22
        pulse.toValue = 0.58
        pulse.duration = 2.6
        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        return pulse
    }

    static func controls(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.92))
    }

    static func panelSection(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top))
    }

    static func page(distance: CGFloat, forward: Bool, reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        let shift = distance * (forward ? 1 : -1)
        return .opacity.combined(with: .offset(x: shift))
    }

    static func symbol(reduceMotion: Bool) -> ContentTransition {
        reduceMotion ? .opacity : .symbolEffect(.replace)
    }

    // Position only. The window controller samples this finite spring during a snap.
    static func snapFraction(elapsed: TimeInterval, reduceMotion: Bool) -> Double {
        guard !reduceMotion, elapsed < surfaceResponse else { return 1 }
        let omega = 2 * Double.pi / surfaceResponse
        let damped = omega * sqrt(1 - surfaceDamping * surfaceDamping)
        return 1 - exp(-surfaceDamping * omega * elapsed)
            * (cos(damped * elapsed) + surfaceDamping * omega / damped * sin(damped * elapsed))
    }
}

extension View {
    @ViewBuilder func motionScale(_ factor: CGFloat, reduceMotion: Bool) -> some View {
        if reduceMotion { self } else { scaleEffect(factor) }
    }

    @ViewBuilder func capsulePresentation(shown: Bool, entering: Bool, reduceMotion: Bool) -> some View {
        if reduceMotion {
            opacity(shown ? 1 : 0)
        } else {
            scaleEffect(shown ? 1 : (entering ? 0.92 : 0.94))
                .offset(y: shown || !entering ? 0 : FlowMotion.entryOffset)
                .opacity(shown ? 1 : 0)
        }
    }
}

/// Placement and persistence use the painted capsule. The additional window pixels
/// are entirely transparent and provide headroom for the entrance and drag transforms.
enum CapsuleSurfaceLayout {
    static let height: CGFloat = 38
    static let insets = EdgeInsets(top: CapsulePlacement.verticalMargin, leading: CapsulePlacement.horizontalMargin,
                                  bottom: CapsulePlacement.verticalMargin, trailing: CapsulePlacement.horizontalMargin)
}
