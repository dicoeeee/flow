import SwiftUI
import FlowCore

struct TimelineEntryEditor: View {
    let review: TimelineReviewStore
    let entry: TimelineEntry?
    let palette: TimelinePalette
    let done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focusedTask: String?
    @State private var tasks: [TimelineTask]
    @State private var previewSeconds: [Int]?
    @State private var start: Date
    @State private var end: Date
    @State private var issue: String?
    @State private var confirmingDelete = false

    init(review: TimelineReviewStore, entry: TimelineEntry?, interval: DateInterval, palette: TimelinePalette, done: @escaping () -> Void) {
        self.review = review
        self.entry = entry
        self.palette = palette
        self.done = done
        _start = State(initialValue: interval.start)
        _end = State(initialValue: interval.end)
        let initial = entry?.tasks ?? []
        _tasks = State(initialValue: initial.isEmpty ? [TimelineTask(title: "")] : initial)
    }

    var body: some View {
        let split = entry.flatMap { saved in
            saved.tasks.count > 1 && saved.tasks.map(\.id) == tasks.map(\.id) ? saved : nil
        }
        let shares = split.map { previewSeconds ?? $0.allocatedSeconds }
        let colors = palette.colors(for: tasks.map { draft in
            entry?.tasks.first { $0.id == draft.id } ?? draft
        })
        VStack(alignment: .leading, spacing: 7) {
            if entry == nil || entry?.kind == .manualActivity {
                HStack(spacing: 4) {
                    DatePicker("开始", selection: $start, in: review.dayBounds, displayedComponents: .hourAndMinute)
                        .labelsHidden().accessibilityLabel("开始时间")
                    Text("–").foregroundStyle(FlowTheme.panelSecondaryText)
                    DatePicker("结束", selection: $end, in: review.dayBounds, displayedComponents: .hourAndMinute)
                        .labelsHidden().accessibilityLabel("结束时间")
                    Spacer()
                }.controlSize(.small).environment(\.locale, Locale(identifier: "zh_CN"))
            }
            ForEach($tasks) { $task in
                if let i = tasks.firstIndex(where: { $0.id == task.id }) {
                    HStack(spacing: 5) {
                        Circle().fill(colors[i]).frame(width: 8, height: 8)
                        TextField("事项名", text: $task.title)
                            .textFieldStyle(.roundedBorder).focused($focusedTask, equals: task.id)
                            .accessibilityLabel("事项名").onSubmit(commit)
                        if let shares {
                            Text(clockText(seconds: shares[i], overtime: false))
                                .font(.caption.monospacedDigit()).foregroundStyle(.primary).fixedSize()
                                .contentTransition(reduceMotion || previewSeconds != nil ? .identity : .numericText())
                                .animation(previewSeconds == nil ? FlowMotion.digit(reduceMotion: reduceMotion) : nil, value: shares[i])
                                .accessibilityLabel(task.title + " " + review.duration(shares[i], precise: true))
                        }
                        if tasks.count > 1 {
                            Button {
                                tasks.removeAll { $0.id == task.id }
                            } label: { Image(systemName: "minus.circle").foregroundStyle(FlowTheme.panelSecondaryText) }
                                .accessibilityLabel("移除" + task.title)
                        }
                    }
                }
            }
            if let split {
                TimelineAllocationBar(review: review, entry: split, colors: colors, previewSeconds: $previewSeconds)
            }
            if let issue { Text(issue).font(.caption).foregroundStyle(FlowTheme.panelErrorText) }
            HStack(spacing: 7) {
                if tasks.count < 3 {
                    Button("+ 事项") {
                        let task = TimelineTask(title: "")
                        tasks.append(task)
                        focusedTask = task.id
                    }
                }
                if entry?.kind == .manualActivity, let id = entry?.id {
                    Button(confirmingDelete ? "删除?" : "删除") {
                        if confirmingDelete { review.deleteManualEntry(id: id); done() } else { confirmingDelete = true }
                    }.foregroundStyle(confirmingDelete ? FlowTheme.panelErrorText : FlowTheme.panelSecondaryText)
                        .animation(FlowMotion.morph(reduceMotion: reduceMotion), value: confirmingDelete)
                }
                Spacer()
                Button("取消", action: done)
                Button("保存", action: commit).foregroundStyle(FlowTheme.panelLinkText).fontWeight(.semibold)
            }.font(.caption).foregroundStyle(FlowTheme.panelSecondaryText)
        }
        .padding(8).background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
        .task {
            if entry == nil || entry?.tasks.isEmpty == true { focusedTask = tasks.first?.id }
        }
        .task(id: confirmingDelete) {
            guard confirmingDelete else { return }
            do { try await Task.sleep(for: FlowMotion.confirmWindow) } catch { return }
            confirmingDelete = false
        }
    }

    private func commit() {
        if let entry, entry.kind != .manualActivity {
            review.updateEntryTasks(id: entry.id, tasks: tasks)
        } else {
            issue = review.addManualEntry(startedAt: start, endedAt: end, tasks: tasks, editing: entry?.id)
            if issue != nil { return }
        }
        done()
    }
}
