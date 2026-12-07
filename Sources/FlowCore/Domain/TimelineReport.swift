import Foundation

public struct TaskTimeBucket: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let listColor: ListColor?
    public fileprivate(set) var seconds = 0
    public fileprivate(set) var segments = 0
    public fileprivate(set) var parallel = false
}

extension TimelineDomain {
    public static func aggregateByTask(entries: [TimelineEntry]) -> [TaskTimeBucket] {
        var buckets: [String: TaskTimeBucket] = [:]
        for entry in entries {
            var counted = Set<String>()
            let tasks = entry.tasks.isEmpty ? [TimelineTask(id: "", title: "自由专注")] : entry.tasks
            let shares = allocateSeconds(total: entry.activeSeconds, count: tasks.count, weights: entry.weights)
            for (task, share) in zip(tasks, shares) {
                let key = task.bucketID
                var bucket = buckets[key] ?? TaskTimeBucket(id: key, title: task.title, listColor: task.listColor)
                bucket.seconds += share
                if counted.insert(key).inserted { bucket.segments += 1 }
                bucket.parallel = bucket.parallel || tasks.count > 1
                buckets[key] = bucket
            }
        }
        return buckets.values.sorted { $0.seconds == $1.seconds ? $0.id < $1.id : $0.seconds > $1.seconds }
    }

    public static func dayKey(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    public static func timeText(_ date: Date, calendar: Calendar) -> String {
        String(format: "%02d:%02d", calendar.component(.hour, from: date), calendar.component(.minute, from: date))
    }

    public static func duration(_ seconds: Int, precise: Bool = false) -> String {
        let minutes = seconds / 60, hours = minutes / 60
        var parts: [String] = []
        if hours > 0 { parts.append("\(hours) 小时") }
        if minutes % 60 > 0 { parts.append("\(minutes % 60) 分") }
        if minutes == 0 || (precise && seconds % 60 != 0) { parts.append("\(seconds % 60) 秒") }
        return parts.joined(separator: " ")
    }

    public static func stats(entries: [TimelineEntry], legacy: TodayStats = TodayStats()) -> TodayStats {
        entries.reduce(into: legacy) { stats, entry in
            if entry.kind == .completedFocus {
                stats.count += 1
                stats.focusSeconds += entry.activeSeconds
            }
        }
    }

    public static func markdownReport(dayKey: String, entries: [TimelineEntry], calendar: Calendar,
                                      legacy: TodayStats = TodayStats()) -> String {
        let stats = stats(entries: entries, legacy: legacy)
        let total = entries.reduce(legacy.focusSeconds) { $0 + $1.activeSeconds }
        let ordered = buildTimelineItems(entries: entries)
        func time(_ date: Date) -> String {
            let day = self.dayKey(date, calendar: calendar)
            return (day == dayKey ? "" : day + " ") + timeText(date, calendar: calendar)
        }
        func title(_ text: String) -> String {
            var result = ""
            for character in text {
                if #"\`*_[]<>#|~"#.contains(character) { result.append("\\") }
                result.append(character)
            }
            return result
        }
        var lines = ["# \(dayKey) 时间回顾", "", "## 当日总览", "",
                     "- 完成 \(stats.count) 次专注，心流 \(duration(stats.focusSeconds, precise: true))",
                     "- 共记录 \(duration(total, precise: true))"]
        if legacy.count > 0 {
            lines.append("- 含旧版汇总 \(legacy.count) 次、\(duration(legacy.focusSeconds, precise: true))，未保存事项与起止时刻")
        }
        lines += ["", "## 事项分布", ""]
        for bucket in aggregateByTask(entries: entries) {
            let parallel = bucket.parallel ? "，含并行分摊" : ""
            lines.append("- \(title(bucket.title)) · \(duration(bucket.seconds, precise: true))（\(bucket.segments) 段\(parallel)）")
        }
        if entries.isEmpty { lines.append("暂无事项明细") }
        lines += ["", "## 时间线", ""]
        for case let .entry(entry) in ordered {
            var line = "- \(time(entry.startedAt))–\(time(entry.endedAt)) · \(entry.kind.label) · \(title(entry.titles)) · \(duration(entry.activeSeconds, precise: true))"
            if entry.overtimeSeconds > 0 { line += "（延展 +\(duration(entry.overtimeSeconds, precise: true))）" }
            lines.append(line)
            if entry.tasks.count > 1 {
                for (task, seconds) in zip(entry.tasks, entry.allocatedSeconds) {
                    lines.append("  - \(title(task.title)) · \(duration(seconds, precise: true))")
                }
            }
        }
        if entries.isEmpty { lines.append("暂无时间段") }
        return lines.joined(separator: "\n") + "\n"
    }
}
