import SwiftUI
import FlowCore

struct DailyTimelineView: View {
    let review: TimelineReviewStore
    let back: () -> Void
    let close: () -> Void
    let copy: (String) -> Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var editing: String?
    @State private var forward = false
    @State private var copyCount = 0
    @State private var copied = false

    var body: some View {
        let palette = TimelinePalette(items: review.displayItems)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 4) {
                Button("‹ 返回", action: back).foregroundStyle(FlowTheme.panelSecondaryText)
                Spacer()
                Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 20, height: 22) }
                    .accessibilityLabel("前一天")
                Text(review.dayLabel).fontWeight(.semibold).monospacedDigit()
                Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 20, height: 22) }
                    .disabled(!review.canGoForwardDay).accessibilityLabel("后一天")
                Spacer()
                Button {
                    if copy(review.copyableMarkdown()) { copied = true; copyCount += 1 }
                } label: {
                    HStack(spacing: 2) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                            .contentTransition(FlowMotion.symbol(reduceMotion: reduceMotion))
                        if copied { Text("已复制").font(.caption2).transition(.opacity) }
                    }.foregroundStyle(copied ? FlowTheme.panelSuccessText : FlowTheme.panelSecondaryText)
                }
                .accessibilityLabel(copied ? "已复制" : "一键复制").help("一键复制")
                Button(action: close) { Image(systemName: "chevron.up").frame(width: 21, height: 22) }
                    .accessibilityLabel("收起")
            }
            .font(.callout)
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                summary(palette)
                Divider()
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(review.displayItems) { item in
                            switch item {
                            case .entry(let entry):
                                entryRow(entry, key: item.id, palette: palette)
                            case .gap(let gap):
                                gapRow(gap, key: item.id, palette: palette)
                            }
                        }
                        if editing == "manual" {
                            editor(nil, interval: review.suggestedInterval, palette: palette)
                        } else {
                            Button("+ 补充时间段") { editing = "manual" }
                                .foregroundStyle(FlowTheme.panelSecondaryText).font(.caption).padding(.vertical, 7)
                        }
                    }
                }
                .frame(maxHeight: 330)
                .defaultScrollAnchor(.top)
            }
            .id(review.selectedDayKey)
            .transition(.asymmetric(insertion: FlowMotion.page(distance: 12, forward: forward, reduceMotion: reduceMotion),
                                    removal: FlowMotion.page(distance: 12, forward: !forward, reduceMotion: reduceMotion)))
            if let issue = review.storageIssue { Text(issue).font(.caption).foregroundStyle(FlowTheme.panelErrorText) }
        }
        .padding(16)
        .animation(FlowMotion.morph(reduceMotion: reduceMotion), value: editing)
        .animation(FlowMotion.surface(reduceMotion: reduceMotion), value: review.displayItems.map(\.id))
        .animation(FlowMotion.tactile(reduceMotion: reduceMotion), value: copied)
        .task(id: copyCount) {
            guard copied else { return }
            do { try await Task.sleep(for: FlowMotion.copyFeedback) } catch { return }
            copied = false
        }
    }

    private func summary(_ palette: TimelinePalette) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("\(review.stats.count) 次专注 · \(review.duration(review.stats.focusSeconds))心流")
                .font(.system(size: 16, weight: .semibold, design: .rounded)).monospacedDigit()
            if review.containsAdditionalTime {
                Text("共记录 " + review.duration(review.totalRecordedSeconds)).font(.caption).foregroundStyle(FlowTheme.panelSecondaryText)
            }
            if review.legacy.count > 0 { Text("含旧版汇总 \(review.legacy.count) 次").font(.caption2).foregroundStyle(FlowTheme.panelSecondaryText) }
            if !review.taskBuckets.isEmpty {
                GeometryReader { geo in
                    let total = Double(max(1, review.taskBuckets.reduce(0) { $0 + $1.seconds }))
                    HStack(spacing: 0) {
                        ForEach(review.taskBuckets) { bucket in
                            palette.color(for: bucket)
                                .frame(width: geo.size.width * Double(bucket.seconds) / total)
                        }
                    }.clipShape(Capsule())
                }.frame(height: 4)
                ForEach(review.taskBuckets.prefix(3)) { bucket in
                    HStack(spacing: 5) {
                        Circle().fill(palette.color(for: bucket)).frame(width: 5, height: 5)
                        Text(bucket.title).lineLimit(1)
                        Spacer()
                        Text(review.duration(bucket.seconds)).monospacedDigit()
                    }.font(.caption).foregroundStyle(FlowTheme.panelSecondaryText)
                }
            }
        }
        .animation(FlowMotion.morph(reduceMotion: reduceMotion), value: review.taskBuckets)
    }

    private func shift(_ delta: Int) {
        forward = delta > 0
        withAnimation(FlowMotion.morph(reduceMotion: reduceMotion)) {
            editing = nil
            copied = false
            review.shiftDay(by: delta)
        }
    }

    private func entryRow(_ entry: TimelineEntry, key: String, palette: TimelinePalette) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Button {
                editing = editing == key ? nil : key
            } label: {
                HStack(spacing: 7) {
                    Text(review.timeText(entry.startedAt) + "–" + review.timeText(entry.endedAt))
                        .font(.system(size: 10)).monospacedDigit().foregroundStyle(FlowTheme.panelSecondaryText)
                    node(entry.kind)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.titles).font(.callout.weight(.medium)).lineLimit(2)
                        if entry.kind != .completedFocus { Text(entry.kind.label).font(.caption2).foregroundStyle(FlowTheme.panelSecondaryText) }
                    }
                    Spacer(minLength: 2)
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(review.duration(entry.activeSeconds)).font(.caption)
                        if entry.overtimeSeconds > 0 {
                            Text("+\(review.duration(entry.overtimeSeconds))").font(.caption2).foregroundStyle(FlowTheme.panelOvertimeText)
                        }
                    }.monospacedDigit()
                }.padding(.vertical, 5).frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityLabel(entry.titles).help(entry.titles)
            if editing == key { editor(entry, interval: DateInterval(start: entry.startedAt, end: max(entry.startedAt, entry.endedAt)), palette: palette) }
        }
    }

    @ViewBuilder private func node(_ kind: TimelineEntryKind) -> some View {
        switch kind {
        case .completedFocus: Circle().fill(FlowTheme.focusAccent).frame(width: 7, height: 7)
        case .partialFocus: Circle().strokeBorder(FlowTheme.focusAccent, style: StrokeStyle(lineWidth: 1, dash: [2, 1.5]))
                .frame(width: 8, height: 8)
        case .manualActivity: Circle().fill(.secondary.opacity(0.42)).frame(width: 6, height: 6)
        }
    }

    @ViewBuilder private func gapRow(_ gap: TimelineGap, key: String, palette: TimelinePalette) -> some View {
        if editing == key {
            editor(nil, interval: DateInterval(start: gap.startedAt, end: gap.endedAt), palette: palette)
        } else {
            Button { editing = key } label: {
                HStack(spacing: 4) {
                    Text(review.timeText(gap.startedAt) + "–" + review.timeText(gap.endedAt)).monospacedDigit()
                    Text("· 空闲 " + review.duration(gap.seconds))
                    Spacer(minLength: 0)
                    Text("+ 补充")
                }.font(.system(size: 10)).foregroundStyle(FlowTheme.panelSecondaryText).padding(6)
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.secondary.opacity(0.35), style: StrokeStyle(dash: [3, 3])))
            }.accessibilityLabel("+ 补充")
        }
    }

    private func editor(_ entry: TimelineEntry?, interval: DateInterval, palette: TimelinePalette) -> some View {
        TimelineEntryEditor(review: review, entry: entry, interval: interval, palette: palette, done: { editing = nil })
            .transition(FlowMotion.panelSection(reduceMotion: reduceMotion))
    }
}
