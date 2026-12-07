import Foundation

/// Session and history share a single in-memory ledger. Publish each edit after atomic replacement.
@MainActor public final class DailyTimelineStore {
    private struct Archive: Codable {
        var entries: [TimelineEntry] = []
        var legacy: [String: TodayStats] = [:]
    }

    public let fileURL: URL
    public let calendar: Calendar
    public private(set) var storageIssue: String?
    var onChange: (() -> Void)?
    private var archive = Archive()
    private var unreadableArchive = false
    private var pendingWrite = false

    public init(fileURL: URL? = nil, defaults: UserDefaults = .standard, timeZone: TimeZone? = nil) {
        let support = URL.applicationSupportDirectory
        self.fileURL = fileURL ?? support.appending(path: "Flow/timeline.json")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone ?? .autoupdatingCurrent
        self.calendar = calendar
        do {
            archive = try JSONDecoder().decode(Archive.self, from: Data(contentsOf: self.fileURL))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            // First run. There may still be aggregate-only days in preferences.
        } catch {
            unreadableArchive = true
            storageIssue = "时间线文件无法读取，原文件已保留。"
        }
        var migrated = false
        let prefix = "flow.stats."
        for (key, value) in defaults.dictionaryRepresentation() where key.hasPrefix(prefix) {
            let day = String(key.dropFirst(prefix.count))
            guard archive.legacy[day] == nil, let data = value as? Data,
                  let stats = try? JSONDecoder().decode(TodayStats.self, from: data),
                  stats.count > 0, stats.focusSeconds >= 0 else { continue }
            archive.legacy[day] = stats
            migrated = true
        }
        if migrated { persist() }
    }

    public func dayKey(for date: Date) -> String { TimelineDomain.dayKey(date, calendar: calendar) }
    public func entries(on day: String) -> [TimelineEntry] { archive.entries.filter { $0.dayKey == day } }
    public func legacy(on day: String) -> TodayStats { archive.legacy[day] ?? TodayStats() }
    public func stats(on day: String) -> TodayStats { TimelineDomain.stats(entries: entries(on: day), legacy: legacy(on: day)) }
    func entry(_ id: UUID) -> TimelineEntry? { archive.entries.first { $0.id == id } }

    @discardableResult
    func record(_ event: TimerEvent, tasks: [TimelineTask]) -> Bool {
        switch event {
        case let .focusTargetReached(id, start, end, seconds):
            return insert(id, kind: .completedFocus, start: start, end: end, active: seconds, planned: seconds, tasks: tasks)
        case let .partialFocusEnded(id, start, end, active, planned):
            return insert(id, kind: .partialFocus, start: start, end: end, active: active, planned: planned, tasks: tasks)
        case let .flowOvertimeSettled(id, delta, end, _):
            guard let i = archive.entries.firstIndex(where: { $0.id == id && $0.kind == .completedFocus }) else { return false }
            guard delta > 0 else { return true }
            if archive.entries[i].overtimeSeconds > 0 && archive.entries[i].endedAt == end { return true }
            archive.entries[i].activeSeconds += delta
            archive.entries[i].overtimeSeconds += delta
            archive.entries[i].endedAt = max(archive.entries[i].endedAt, end)
            return persist()
        case .breakFinished: return true
        }
    }

    private func insert(_ id: UUID, kind: TimelineEntryKind, start: Date, end: Date, active: Int,
                        planned: Int, tasks: [TimelineTask]) -> Bool {
        guard entry(id) == nil else { return true }
        archive.entries.append(TimelineEntry(id: id, dayKey: dayKey(for: end), kind: kind, startedAt: start,
            endedAt: end, activeSeconds: active, plannedSeconds: planned, overtimeSeconds: 0,
            tasks: TimelineDomain.cleanTasks(tasks), weights: nil))
        return persist()
    }

    func overlaps(start: Date, end: Date, except id: UUID?) -> Bool {
        archive.entries.contains { $0.id != id && $0.startedAt < end && $0.endedAt > start }
    }

    @discardableResult
    func writeManual(id: UUID?, start: Date, end: Date, tasks: [TimelineTask]) -> Bool {
        let active = Int(end.timeIntervalSince(start))
        guard active > 0, !overlaps(start: start, end: end, except: id) else { return false }
        let original = archive.entries
        let committed: Bool
        if let id {
            guard let i = archive.entries.firstIndex(where: { $0.id == id && $0.kind == .manualActivity }) else { return false }
            archive.entries[i].startedAt = start
            archive.entries[i].endedAt = end
            archive.entries[i].activeSeconds = active
            setTasks(tasks, at: i)
            committed = persist()
        } else {
            committed = insert(UUID(), kind: .manualActivity, start: start, end: end, active: active, planned: 0, tasks: tasks)
        }
        if !committed {
            // The editor retains its draft on failure. Retrying must not overlap a phantom entry.
            archive.entries = original
            onChange?()
        }
        return committed
    }

    @discardableResult
    func updateTasks(id: UUID, tasks: [TimelineTask]) -> Bool {
        guard let i = archive.entries.firstIndex(where: { $0.id == id }) else { return false }
        setTasks(tasks, at: i)
        return persist()
    }

    private func setTasks(_ tasks: [TimelineTask], at i: Int) {
        let cleaned = TimelineDomain.cleanTasks(tasks)
        if archive.entries[i].tasks.map(\.id) != cleaned.map(\.id) { archive.entries[i].weights = nil }
        archive.entries[i].tasks = cleaned
    }

    func updateWeights(id: UUID, weights: [Double]?) {
        guard let i = archive.entries.firstIndex(where: { $0.id == id }) else { return }
        if let weights {
            guard weights.count == archive.entries[i].tasks.count, weights.allSatisfy({ $0 > 0 && $0.isFinite }) else { return }
        }
        archive.entries[i].weights = weights
        persist()
    }

    public func deleteManualEntry(id: UUID) {
        guard let i = archive.entries.firstIndex(where: { $0.id == id && $0.kind == .manualActivity }) else { return }
        let id = archive.entries[i].id
        archive.entries.removeAll { $0.id == id }
        persist()
    }

    func retryPendingWrite() {
        if pendingWrite { persist() }
    }

    @discardableResult private func persist() -> Bool {
        // Keep unsaved changes in memory for the next write, never replace an unreadable original.
        defer { onChange?() }
        guard !unreadableArchive else { return false }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(archive).write(to: fileURL, options: .atomic)
            pendingWrite = false
            storageIssue = nil
            return true
        } catch {
            pendingWrite = true
            storageIssue = "时间线更改暂存于本次会话，无法写入磁盘。"
            return false
        }
    }
}
