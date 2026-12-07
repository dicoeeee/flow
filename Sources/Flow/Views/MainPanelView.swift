import SwiftUI
import FlowCore

@MainActor @Observable final class PanelNavigation {
    var reviewing = false
}

struct MainPanelView: View {
    let store: FlowStore
    let copy: (String) -> Bool
    let navigation: PanelNavigation
    let close: () -> Void
    let quit: () -> Void
    var panelVisible = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if navigation.reviewing {
                DailyTimelineView(review: store.timeline, back: { navigation.reviewing = false }, close: close, copy: copy)
                    .transition(FlowMotion.page(distance: 16, forward: true, reduceMotion: reduceMotion))
            } else {
                focusPanel.transition(FlowMotion.page(distance: 16, forward: false, reduceMotion: reduceMotion))
            }
        }
        .frame(width: 328).fixedSize(horizontal: false, vertical: true)
        .buttonStyle(FlowTactileButtonStyle())
        .animation(FlowMotion.morph(reduceMotion: reduceMotion), value: navigation.reviewing)
        .background { FlowTheme.panelBackground.ignoresSafeArea() }
    }

    private var focusPanel: some View {
        let phase = store.phase
        return VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 8) {
                FlowMark()
                Text("Flow").font(.system(size: 18, weight: .semibold, design: .rounded))
                Spacer()
                utility(store.settings.isMuted ? "speaker.slash" : "speaker.wave.2",
                        label: store.settings.isMuted ? "开启提示音" : "静音", action: store.toggleMute)
                utility("chevron.up", label: "收起", action: close)
            }
            Divider()
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Circle().fill(FlowTheme.accent(phase)).frame(width: 6, height: 6)
                    Text(phase == .idle ? "专注" : phase.label).font(.callout.weight(.medium))
                        .foregroundStyle(FlowTheme.panelSecondaryText)
                }
                HStack(alignment: .lastTextBaseline) {
                    PanelClock(store: store, phase: phase, visible: panelVisible)
                    Spacer(minLength: 4)
                    if phase == .idle {
                        Text("休息 \(store.settings.breakMinutes) 分钟")
                            .monospacedDigit().font(.callout).foregroundStyle(FlowTheme.panelSecondaryText)
                    }
                }
                if store.canEditSessionTasks {
                    ActiveSessionTasks(store: store)
                } else if !store.sessionTasks.isEmpty {
                    Text(store.sessionTasks.map(\.title).joined(separator: " · "))
                        .font(.callout).foregroundStyle(FlowTheme.panelSecondaryText).lineLimit(2)
                }
            }
            if phase == .idle {
                DurationPickerView(store: store)
                Divider()
                RemindersSectionView(store: store)
                Button(action: store.startFocus) {
                    Label("开始专注", systemImage: "play.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 36)
                        .background(FlowTheme.focusButtonFill, in: RoundedRectangle(cornerRadius: 10))
                }
            } else {
                if phase.stage == .flowOvertime {
                    MinuteStepper(label: "本次休息", minutes: store.settings.breakMinutes,
                                  limit: 60, set: store.adjustUpcomingBreak)
                    .padding(.horizontal, 9).padding(.vertical, 3)
                    .background(FlowTheme.flowAccent.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                    .transition(.opacity)
                }
                SessionActions(store: store, phase: phase, overtimeTint: FlowTheme.panelOvertimeText,
                               breakTint: FlowTheme.panelSuccessText)
            }
            Divider()
            HStack(spacing: 6) {
                Button {
                    store.timeline.resetToToday()
                    navigation.reviewing = true
                } label: {
                    HStack(spacing: 3) {
                        Text(store.today.summary ?? "时间线").font(.caption).monospacedDigit().lineLimit(1)
                            .contentTransition(reduceMotion ? .identity : .numericText(countsDown: false))
                            .animation(FlowMotion.digit(reduceMotion: reduceMotion), value: store.today)
                        Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold))
                    }
                    .padding(.vertical, 3)
                }
                .accessibilityLabel(store.today.summary ?? "时间线")
                Spacer(minLength: 0)
                Button(action: quit) {
                    Label("退出 Flow", systemImage: "power")
                        .font(.system(size: 10)).padding(.horizontal, 3).padding(.vertical, 2)
                }
            }
            .foregroundStyle(FlowTheme.panelSecondaryText)
            .animation(FlowMotion.surface(reduceMotion: reduceMotion), value: store.today.count > 0)
        }
        .padding(18)
        .animation(FlowMotion.surface(reduceMotion: reduceMotion), value: phase)
    }

    private func utility(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 13, weight: .medium))
                .foregroundStyle(FlowTheme.panelSecondaryText).frame(width: 25, height: 25)
                .contentTransition(FlowMotion.symbol(reduceMotion: reduceMotion))
                .animation(FlowMotion.tactile(reduceMotion: reduceMotion), value: icon)
        }.help(label).accessibilityLabel(label)
    }
}

private struct PanelClock: View {
    let store: FlowStore
    let phase: FlowPhase
    let visible: Bool

    var body: some View {
        let seconds = phase == .idle ? store.settings.focusMinutes * 60 : (visible ? store.seconds : 0)
        ClockDigits(seconds: seconds, overtime: phase.stage == .flowOvertime, size: 46)
    }
}

/// Both surfaces dispatch the same phase-gated actions, including the in-place end confirmation.
struct SessionActions: View {
    let store: FlowStore
    let phase: FlowPhase
    var expand: (() -> Void)?
    var overtimeTint: Color = FlowTheme.flowAccent
    var breakTint: Color = FlowTheme.breakAccent

    var body: some View {
        HStack(spacing: 2) {
            if phase == .breakCompleted {
                ActionChip(title: "下一轮", tint: breakTint) { Task { await store.startNextRound() } }
                ActionChip(title: "关闭", action: store.dismissBreak)
            } else if let stage = phase.stage {
                if stage == .flowOvertime {
                    ActionChip(title: "去休息", tint: overtimeTint, action: store.takeBreak)
                }
                ActionChip(title: phase.isPaused ? "继续" : "暂停", symbol: phase.isPaused ? "play.fill" : "pause.fill") {
                    if phase.isPaused { store.resume() } else { store.pause() }
                }
                if stage == .breaking { ActionChip(title: "跳过", action: store.skipBreak) }
                if let expand { ActionChip(title: "展开", action: expand) }
                if stage == .focusing {
                    ConfirmEndChip(perform: store.cancelFocus)
                } else if stage == .flowOvertime {
                    ActionChip(title: "完成", action: store.finishFlow)
                }
            }
        }
        .fixedSize()
    }
}
