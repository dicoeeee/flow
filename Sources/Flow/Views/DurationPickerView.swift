import SwiftUI
import FlowCore

struct DurationPickerView: View {
    let store: FlowStore
    @Namespace private var segments
    @State private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 9) {
            HStack(spacing: 2) {
                ForEach(DurationPreset.allCases, id: \.rawValue) { preset in
                    segment("\(preset.rawValue) / \(preset.breakMinutes)", selected: store.settings.preset == preset) {
                        expanded = false
                        store.selectPreset(preset)
                    }
                }
                segment("自定义", selected: store.settings.isCustom, icon: expanded ? "chevron.up" : "chevron.down") {
                    expanded.toggle()
                }
            }
            .padding(3)
            .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 10))
            if expanded {
                VStack(spacing: 4) {
                    MinuteStepper(label: "专注", minutes: store.settings.focusMinutes, limit: 180) {
                        store.customize(focus: $0, rest: store.settings.breakMinutes)
                    }
                    MinuteStepper(label: "休息", minutes: store.settings.breakMinutes, limit: 60) {
                        store.customize(focus: store.settings.focusMinutes, rest: $0)
                    }
                }
                .padding(.horizontal, 9)
                .transition(FlowMotion.panelSection(reduceMotion: reduceMotion))
            }
        }
        .clipped()
        .animation(FlowMotion.morph(reduceMotion: reduceMotion), value: expanded)
        .animation(FlowMotion.morph(reduceMotion: reduceMotion), value: store.settings.preset)
    }

    private func segment(_ title: String, selected: Bool, icon: String? = nil,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Text(title).monospacedDigit()
                if let icon {
                    Image(systemName: icon).font(.system(size: 8, weight: .semibold))
                        .contentTransition(FlowMotion.symbol(reduceMotion: reduceMotion))
                        .animation(FlowMotion.tactile(reduceMotion: reduceMotion), value: icon)
                }
            }
            .font(.system(size: 12, weight: selected ? .semibold : .regular)).lineLimit(1)
            .frame(maxWidth: .infinity).frame(height: 27)
            .foregroundStyle(selected ? Color.primary : FlowTheme.panelSecondaryText)
            .background {
                if selected {
                    let pill = RoundedRectangle(cornerRadius: 7)
                        .fill(.background).overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.primary.opacity(0.07)))
                    if reduceMotion { pill.transition(.opacity) }
                    else { pill.matchedGeometryEffect(id: "presetPill", in: segments) }
                }
            }
        }
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct MinuteStepper: View {
    let label: String
    let minutes: Int
    let limit: Int
    let set: (Int) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 6) {
            Text(label).font(.callout).foregroundStyle(FlowTheme.panelSecondaryText)
            Spacer()
            step(-1)
            Menu {
                ForEach([1, 5, 10, 15, 25, 30, 45, 60, 90, 120, 180].filter { $0 <= limit }, id: \.self) { n in
                    Button("\(n) 分钟") { if n != minutes { set(n) } }
                }
            } label: {
                Text("\(minutes) 分钟").font(.callout).monospacedDigit()
                    .contentTransition(reduceMotion ? .identity : .numericText(value: Double(minutes)))
                    .animation(FlowMotion.digit(reduceMotion: reduceMotion), value: minutes)
                    .frame(minWidth: 52)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("\(label) \(minutes) 分钟").help("快捷选择\(label)时长")
            step(1)
        }
        .frame(height: 28)
    }

    private func step(_ delta: Int) -> some View {
        Button { set(minutes + delta) } label: {
            Image(systemName: delta < 0 ? "minus" : "plus")
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 23, height: 22).background(.primary.opacity(0.055), in: Capsule())
        }
        .disabled(delta < 0 ? minutes <= 1 : minutes >= limit)
        .accessibilityLabel("\(label)\(delta < 0 ? "减少" : "增加")一分钟")
    }
}
