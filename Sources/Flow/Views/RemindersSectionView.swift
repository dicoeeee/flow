import SwiftUI
import FlowCore

struct RemindersSectionView: View {
    let store: FlowStore
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showLoading = false

    @State private var limitNotice = 0
    @State private var showLimit = false

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("高优先级事项").font(.system(size: 12, weight: .semibold))
                Spacer()
                if showLimit { Text("最多同时专注 3 项").font(.caption).foregroundStyle(FlowTheme.panelSecondaryText).transition(.opacity) }
            }
            Group {
                switch store.authorization {
                case .notDetermined:
                    accessRow("系统会请求提醒事项完整访问权限，Flow 仅只读高优先级任务，不作任何修改",
                              button: "连接提醒事项", icon: "link") {
                        Task { await store.connectReminders() }
                    }
                    .disabled(store.isRequestingAccess)
                case .denied:
                    accessRow("未开启提醒事项读取权限", button: "打开系统设置", icon: "arrow.up.forward") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders") {
                            openURL(url)
                        }
                    }
                case .authorized:
                    if !store.reminders.isEmpty {
                        ScrollView {
                            LazyVStack(spacing: 2) {
                                ForEach(store.reminders) { item in row(item) }
                            }
                        }
                        .frame(height: CGFloat(min(5, store.reminders.count)) * 32)
                    } else if store.isLoadingReminders {
                        ZStack(alignment: .leading) {
                            Color.clear
                            if showLoading { Text("正在读取…").foregroundStyle(FlowTheme.panelSecondaryText).transition(.opacity) }
                        }.frame(height: 24)
                    } else {
                        Text("暂无高优先级事项，可直接开始专注")
                            .font(.callout).foregroundStyle(FlowTheme.panelSecondaryText).padding(.vertical, 4)
                    }
                }
            }
            .transition(.opacity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(FlowMotion.morph(reduceMotion: reduceMotion), value: store.authorization)
        .animation(FlowMotion.morph(reduceMotion: reduceMotion), value: store.reminders.isEmpty)
        .animation(FlowMotion.tactile(reduceMotion: reduceMotion), value: showLoading)
        .task(id: limitNotice) {
            guard limitNotice > 0 else { return }
            showLimit = true
            do { try await Task.sleep(for: FlowMotion.copyFeedback) } catch { return }
            showLimit = false
        }
        .task(id: store.isLoadingReminders) {
            showLoading = false
            guard store.isLoadingReminders else { return }
            do { try await Task.sleep(for: FlowMotion.loadingDelay) } catch { return }
            showLoading = true
        }
    }

    private func accessRow(_ message: String, button: String, icon: String,
                           action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(message).font(.callout).foregroundStyle(FlowTheme.panelSecondaryText)
                .fixedSize(horizontal: false, vertical: true).lineSpacing(2)
            Button(action: action) {
                Label(button, systemImage: icon).font(.system(size: 11, weight: .medium))
                    .foregroundStyle(FlowTheme.panelLinkText).padding(.horizontal, 8).frame(height: 23)
                    .background(FlowTheme.focusAccent.opacity(0.10), in: Capsule())
            }
        }
    }

    private func row(_ item: ReminderItem) -> some View {
        let selected = store.selectedIDs.contains(item.id)
        let color = Color(red: item.listColor.red, green: item.listColor.green, blue: item.listColor.blue)
        return Button { if !store.toggleReminder(item.id) { limitNotice += 1 } } label: {
            HStack(spacing: 8) {
                ZStack {
                    Circle().fill(color).frame(width: 6, height: 6)
                    Circle().strokeBorder(FlowTheme.focusAccent, lineWidth: 1.4)
                        .frame(width: 13, height: 13)
                        .motionScale(selected ? 1 : 0.7, reduceMotion: reduceMotion)
                        .opacity(selected ? 1 : 0)
                }.frame(width: 16)
                Text(item.title).font(.callout).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 4)
                if let hint = item.dueHint(on: Date()) {
                    Text(hint).font(.caption).foregroundStyle(FlowTheme.panelSecondaryText)
                }
            }
            .padding(.horizontal, 7).frame(height: 30)
            .background(FlowTheme.focusAccent.opacity(selected ? 0.10 : 0), in: RoundedRectangle(cornerRadius: 7))
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .animation(FlowMotion.tactile(reduceMotion: reduceMotion), value: selected)
    }
}
