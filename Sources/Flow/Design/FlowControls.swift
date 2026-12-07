import SwiftUI
import FlowCore

struct FlowTactileButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(RoundedRectangle(cornerRadius: 7))
            .background(.primary.opacity(configuration.isPressed ? 0.12 : (hovering ? 0.055 : 0)),
                        in: RoundedRectangle(cornerRadius: 7))
            .motionScale(configuration.isPressed ? 0.96 : 1, reduceMotion: reduceMotion)
            .onHover { hovering = $0 }
            .animation(FlowMotion.tactile(reduceMotion: reduceMotion), value: configuration.isPressed)
            .animation(FlowMotion.tactile(reduceMotion: reduceMotion), value: hovering)
    }
}

struct FlowMark: View {
    private static let icon = (Bundle.main.object(forInfoDictionaryKey: "CFBundleIconFile") as? String)
        .flatMap { Bundle.main.image(forResource: $0) }

    var body: some View {
        Group {
            if let icon = Self.icon {
                Image(nsImage: icon).resizable().interpolation(.high).scaledToFit()
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 8).fill(FlowTheme.focusAccent.opacity(0.12))
                    Image(systemName: "circle.lefthalf.filled")
                        .font(.system(size: 16, weight: .medium)).rotationEffect(.degrees(-35))
                        .foregroundStyle(FlowTheme.focusAccent)
                }
            }
        }
        .frame(width: 30, height: 30)
        .accessibilityHidden(true)
    }
}

struct ProgressRing: View {
    let phase: FlowPhase
    let progress: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let tint = FlowTheme.accent(phase)
        ZStack {
            Circle().stroke(tint.opacity(0.20), lineWidth: 2)
            Circle().trim(from: 0, to: max(0.03, progress))
                .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(phase == .focusing || phase == .breaking ? FlowMotion.digit(reduceMotion: reduceMotion) : nil,
                           value: progress)
            if phase.isPaused {
                Image(systemName: "pause.fill").font(.system(size: 6, weight: .bold))
            } else {
                Circle().fill(tint).frame(width: 3.5, height: 3.5)
            }
        }
        .foregroundStyle(tint)
        .frame(width: 13, height: 13)
        .animation(FlowMotion.surface(reduceMotion: reduceMotion), value: phase)
        .accessibilityLabel(phase.label)
    }
}

struct ClockDigits: View {
    let seconds: Int
    let overtime: Bool
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(clockText(seconds: seconds, overtime: overtime))
            .font(.system(size: size, weight: .medium, design: .rounded))
            .monospacedDigit()
            .contentTransition(reduceMotion ? .identity : .numericText(countsDown: !overtime))
            .animation(FlowMotion.digit(reduceMotion: reduceMotion), value: seconds)
            .fixedSize()
    }
}

struct ActionChip: View {
    let title: String
    var symbol: String?
    var tint: Color?
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let symbol {
                    Image(systemName: symbol)
                        .contentTransition(FlowMotion.symbol(reduceMotion: reduceMotion))
                        .animation(FlowMotion.tactile(reduceMotion: reduceMotion), value: symbol)
                }
                Text(title)
            }
            .font(.system(size: 12, weight: tint == nil ? .medium : .semibold))
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 7).frame(height: 25)
            .foregroundStyle(tint ?? .primary)
            .background((tint ?? .clear).opacity(0.17), in: Capsule())
        }
        .accessibilityLabel(title)
    }
}

struct ConfirmEndChip: View {
    let perform: () -> Void
    @State private var armed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ActionChip(title: armed ? "结束?" : "结束", tint: armed ? FlowTheme.destructiveTint : nil) {
            if armed { armed = false; perform() } else { armed = true }
        }
        .animation(FlowMotion.morph(reduceMotion: reduceMotion), value: armed)
        .task(id: armed) {
            guard armed else { return }
            do { try await Task.sleep(for: FlowMotion.confirmWindow) } catch { return }
            armed = false
        }
        .onDisappear { armed = false }
    }
}
