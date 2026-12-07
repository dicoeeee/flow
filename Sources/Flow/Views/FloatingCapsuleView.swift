import SwiftUI
import FlowCore

/// Ephemeral pointer and presentation state shared with the non-key hosting view.
@MainActor @Observable final class CapsuleInteraction {
    var presented = false
    var dragging = false
    var sideDocked = false
    var alignment = CapsuleAlignment.trailing
    var availableWidth: CGFloat = 700
    private(set) var hovered = false
    @ObservationIgnored private var pendingExit: Task<Void, Never>?

    func pointer(inside: Bool) {
        if inside {
            pendingExit?.cancel()
            pendingExit = nil
            if presented && !dragging { hovered = true }
        } else if hovered && pendingExit == nil {
            pendingExit = Task { [weak self] in
                do { try await Task.sleep(for: FlowMotion.hoverExit) } catch { return }
                self?.clearHover()
            }
        }
    }

    func clearHover() {
        pendingExit?.cancel()
        pendingExit = nil
        hovered = false
    }
}

private struct CapsuleStage: Equatable {
    var phase: FlowPhase = .focusing
    var tasks: [TimelineTask] = []
}

enum CapsuleWindowFit { case reserve, painted, fit }

private struct CapsuleWidth: ViewModifier, Animatable {
    nonisolated var width: CGFloat
    let edge: Alignment
    let report: (CGFloat) -> Void

    nonisolated var animatableData: CGFloat {
        get { width }
        set { width = newValue }
    }

    func body(content: Content) -> some View {
        content.frame(width: width, height: CapsuleSurfaceLayout.height, alignment: edge)
            .onChange(of: width, initial: true) { _, current in report(current) }
    }
}

struct FloatingCapsuleView: View {
    let store: FlowStore
    let interaction: CapsuleInteraction
    let expand: () -> Void
    let resized: (CGSize, CapsuleWindowFit) -> Void
    let didHide: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var last = CapsuleStage()
    @State private var idealWidth: CGFloat = 96
    @State private var paintedWidth: CGFloat = 96
    @State private var widthRevision = 0
    @State private var shown = false
    @State private var entering = true

    var body: some View {
        let current = CapsuleStage(phase: store.phase, tasks: store.sessionTasks)
        let data = current.phase == .idle ? last : current
        let trailing = interaction.alignment == .trailing
        let controls = data.phase == .breakCompleted || (interaction.hovered && !interaction.dragging)
        let edge: Alignment = trailing ? .trailing : .leading
        HStack(spacing: 8) {
            if controls && trailing { actions(data.phase) }
            readout(data, controls: controls)
            if controls && !trailing { actions(data.phase) }
        }
        .padding(.horizontal, 12)
        .fixedSize()
        .onGeometryChange(for: CGFloat.self) { ceil($0.size.width) } action: { width in
            idealWidth = width
            fitContent(width)
        }
        .modifier(CapsuleWidth(width: paintedWidth, edge: edge) { width in
            resized(CGSize(width: width, height: CapsuleSurfaceLayout.height), .painted)
        })
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(FlowTheme.accent(data.phase).opacity(0.34)))
        .overlay {
            if data.phase == .flowOvertime {
                BreathingHalo().allowsHitTesting(false).accessibilityHidden(true).transition(.opacity)
            }
        }
        .clipShape(Capsule())
        .motionScale(interaction.dragging ? FlowMotion.dragScale : 1, reduceMotion: reduceMotion)
        .animation(FlowMotion.tactile(reduceMotion: reduceMotion), value: interaction.dragging)
        .animation(FlowMotion.surface(reduceMotion: reduceMotion), value: data.phase)
        .animation(interaction.dragging ? nil : FlowMotion.morph(reduceMotion: reduceMotion), value: controls)
        .buttonStyle(FlowTactileButtonStyle())
        .capsulePresentation(shown: shown, entering: entering, reduceMotion: reduceMotion)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: edge)
        .padding(CapsuleSurfaceLayout.insets)
        .onChange(of: interaction.availableWidth) { _, _ in fitContent(idealWidth) }
        .onChange(of: interaction.dragging) { _, dragging in
            if dragging {
                widthRevision += 1
                resized(CGSize(width: paintedWidth, height: CapsuleSurfaceLayout.height), .fit)
            }
        }
        .onChange(of: current, initial: true) { _, value in
            if value.phase != .idle { last = value }
        }
        .onChange(of: interaction.presented, initial: true) { _, visible in
            entering = visible
            withAnimation(FlowMotion.surface(reduceMotion: reduceMotion), completionCriteria: .removed) {
                shown = visible
            } completion: {
                if !interaction.presented { didHide() }
            }
        }
    }

    private func fitContent(_ width: CGFloat) {
        let target = min(width, interaction.availableWidth)
        guard target != paintedWidth else { return }
        widthRevision += 1
        let revision = widthRevision
        let size = CGSize(width: target, height: CapsuleSurfaceLayout.height)
        if interaction.dragging || !shown {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { paintedWidth = target }
            resized(size, .fit)
        } else {
            resized(size, .reserve)
            withAnimation(FlowMotion.morph(reduceMotion: reduceMotion), completionCriteria: .removed) {
                paintedWidth = target
            } completion: {
                if widthRevision == revision { resized(size, .fit) }
            }
        }
    }

    private func actions(_ phase: FlowPhase) -> some View {
        SessionActions(store: store, phase: phase, expand: expand)
            .transition(FlowMotion.controls(reduceMotion: reduceMotion))
    }

    private func readout(_ data: CapsuleStage, controls: Bool) -> some View {
        let tasks = data.phase == .breakCompleted ? [] : data.tasks
        let titleBeforeTime = interaction.sideDocked && interaction.alignment == .trailing
        return HStack(spacing: 7) {
            if titleBeforeTime, !tasks.isEmpty { taskTitle(tasks) }
            CapsuleClockLeaf(store: store, phase: data.phase)
            if data.phase == .breakCompleted {
                Text(data.phase.label).font(.system(size: 13, weight: .semibold))
            } else if !titleBeforeTime, !tasks.isEmpty { taskTitle(tasks) }
        }
        .accessibilityElement(children: .combine)
    }

    private func taskTitle(_ tasks: [TimelineTask]) -> some View {
        HStack(spacing: 3) {
            Text(tasks[0].title).lineLimit(1).truncationMode(.tail)
            if tasks.count > 1 { Text("等 \(tasks.count) 项").fixedSize() }
        }
        .font(.callout).foregroundStyle(.secondary)
        .frame(maxWidth: max(0, min(136, interaction.availableWidth - 300)), alignment: .leading)
        .help(tasks.map(\.title).joined(separator: "\n"))
    }
}

/// This leaf owns the 1 Hz dependency. The shell, halo and hover controls depend
/// only on stage or actual width changes. Keep the preceding reading for the exit fade.
private struct CapsuleClockLeaf: View {
    private struct Reading: Equatable {
        var seconds = 0
        var progress = 1.0
        var active = false
    }
    let store: FlowStore
    let phase: FlowPhase
    @State private var last = Reading()

    var body: some View {
        let live = Reading(seconds: store.seconds, progress: store.progress, active: store.phase != .idle)
        let displayed = live.active ? live : last
        HStack(spacing: 7) {
            ProgressRing(phase: phase, progress: displayed.progress)
            if phase != .breakCompleted {
                let overtime = phase.stage == .flowOvertime
                CapsuleDigits(text: clockText(seconds: displayed.seconds, overtime: overtime), overtime: overtime)
                    .fixedSize()
            }
        }
        .onChange(of: live) { prior, current in
            if prior.active && !current.active { last = prior }
        }
    }
}
