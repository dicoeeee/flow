import SwiftUI
import FlowCore

struct ActiveSessionTasks: View {
    let store: FlowStore
    @State private var expanded = false
    @State private var title = ""
    @FocusState private var enteringLabel: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(store.sessionTasks) { task in
                HStack(spacing: 6) {
                    Circle().fill(FlowTheme.taskColor(task.listColor, title: task.title)).frame(width: 6, height: 6)
                    Text(task.title).font(.callout).lineLimit(1).help(task.title)
                    Spacer()
                    if expanded {
                        Button { store.removeTask(task.id) } label: {
                            Image(systemName: "xmark").font(.caption2).frame(width: 20, height: 20)
                        }.accessibilityLabel("移除" + task.title)
                    }
                }
            }
            Button(expanded ? "收起事项" : "+ 添加事项") { expanded.toggle() }
                .font(.caption).foregroundStyle(FlowTheme.panelLinkText)
            if expanded {
                VStack(alignment: .leading, spacing: 8) {
                    RemindersSectionView(store: store)
                    if store.sessionTasks.count < 3 {
                        HStack(spacing: 5) {
                            TextField("自定义事项", text: $title).textFieldStyle(.roundedBorder)
                                .focused($enteringLabel).onSubmit(addLabel)
                            Button("添加", action: addLabel).font(.caption)
                                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    } else {
                        Text("最多同时专注 3 项").font(.caption).foregroundStyle(FlowTheme.panelSecondaryText)
                    }
                }
                .transition(FlowMotion.panelSection(reduceMotion: reduceMotion))
            }
        }
        .padding(.top, 3)
        .animation(FlowMotion.morph(reduceMotion: reduceMotion), value: expanded)
        .animation(FlowMotion.tactile(reduceMotion: reduceMotion), value: store.sessionTasks)
    }

    private func addLabel() {
        if store.addLabel(title) { title = ""; enteringLabel = false }
    }
}
