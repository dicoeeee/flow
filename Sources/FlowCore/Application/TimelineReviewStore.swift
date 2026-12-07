import Foundation

@MainActor @Observable public final class TimelineReviewStore {
    public private(set) var selectedDate: Date
    public private(set) var selectedDayKey: String
    public private(set) var todayKey: String
    public private(set) var displayItems: [TimelineItem] = []
    public private(set) var taskBuckets: [TaskTimeBucket] = []
    public private(set) var stats = TodayStats()
    public private(set) var legacy = TodayStats()
    public private(set) var totalRecordedSeconds = 0
    public private(set) var containsAdditionalTime = false
    public private(set) var storageIssue: String?
    private let ledger: DailyTimelineStore
    private let clock: @Sendable () -> ClockReading
    public var calendar: Calendar { ledger.calendar }

    init(ledger: DailyTimelineStore, clock: @escaping @Sendable () -> ClockReading) {
        self.ledger = ledger
        self.clock = clock
        let date = ledger.calendar.startOfDay(for: clock().wallDate)
        selectedDate = date
        let key = ledger.dayKey(for: date)
        selectedDayKey = key
        todayKey = key
        reload()
    }

    public var canGoForwardDay: Bool { selectedDayKey < todayKey }
    public var dayLabel: String {
        if selectedDayKey == todayKey { return "今天" }
        if let next = calendar.date(byAdding: .day, value: 1, to: selectedDate), ledger.dayKey(for: next) == todayKey { return "昨天" }
        return "\(calendar.component(.month, from: selectedDate))月\(calendar.component(.day, from: selectedDate))日"
    }

    public func resetToToday() { select(clock().wallDate) }
    public func shiftDay(by days: Int) {
        guard let next = calendar.date(byAdding: .day, value: days, to: selectedDate) else { return }
        select(min(next, clock().wallDate))
    }

    func dayChanged(to now: Date) {
        let followedToday = selectedDayKey == todayKey
        todayKey = ledger.dayKey(for: now)
        if followedToday || selectedDayKey > todayKey { select(now) } else { reload() }
    }

    private func select(_ date: Date) {
        selectedDate = calendar.startOfDay(for: date)
        selectedDayKey = ledger.dayKey(for: selectedDate)
        todayKey = ledger.dayKey(for: clock().wallDate)
        reload()
    }

    func reload() {
        let entries = ledger.entries(on: selectedDayKey)
        legacy = ledger.legacy(on: selectedDayKey)
        stats = TimelineDomain.stats(entries: entries, legacy: legacy)
        totalRecordedSeconds = entries.reduce(legacy.focusSeconds) { $0 + $1.activeSeconds }
        containsAdditionalTime = entries.contains { $0.kind != .completedFocus }
        displayItems = TimelineDomain.buildTimelineItems(entries: entries)
        taskBuckets = TimelineDomain.aggregateByTask(entries: entries)
        storageIssue = ledger.storageIssue
    }

    public var dayBounds: ClosedRange<Date> {
        let interval = calendar.dateInterval(of: .day, for: selectedDate)!
        return interval.start...interval.end.addingTimeInterval(-60)
    }

    public var suggestedInterval: DateInterval {
        let bounds = dayBounds
        let latest = ledger.entries(on: selectedDayKey).map(\.endedAt).max()
        let now = calendar.dateInterval(of: .minute, for: clock().wallDate)?.start ?? clock().wallDate
        let start = min(bounds.upperBound.addingTimeInterval(-60),
                        max(bounds.lowerBound, latest ?? min(now, bounds.upperBound).addingTimeInterval(-900)))
        return DateInterval(start: start, end: min(bounds.upperBound, start.addingTimeInterval(900)))
    }

    public func timeText(_ date: Date) -> String { TimelineDomain.timeText(date, calendar: calendar) }
    public func duration(_ seconds: Int, precise: Bool = false) -> String { TimelineDomain.duration(seconds, precise: precise) }
    public func movingBoundary(_ index: Int, to fraction: Double, in parts: [Int]) -> [Int] {
        TimelineDomain.movingBoundary(index, to: fraction, in: parts)
    }

    public func updateEntryTasks(id: UUID, tasks: [TimelineTask]) { ledger.updateTasks(id: id, tasks: tasks) }
    public func updateEntryWeights(id: UUID, weights: [Double]?) { ledger.updateWeights(id: id, weights: weights) }

    /// UI can keep an invalid draft (including marked IME text) open and show the returned explanation.
    @discardableResult public func addManualEntry(startedAt: Date, endedAt: Date, tasks: [TimelineTask],
                                                  editing id: UUID? = nil) -> String? {
        let bounds = dayBounds
        let start = max(bounds.lowerBound, min(bounds.upperBound, startedAt))
        let end = max(bounds.lowerBound, min(bounds.upperBound, endedAt))
        guard end.timeIntervalSince(start) >= 1 else { return "结束时间须晚于开始时间" }
        guard !TimelineDomain.cleanTasks(tasks).isEmpty else { return "请输入事项名" }
        guard !ledger.overlaps(start: start, end: end, except: id) else { return "这段时间与已有记录重叠" }
        guard ledger.writeManual(id: id, start: start, end: end, tasks: tasks) else { return ledger.storageIssue ?? "时间段无法保存" }
        return nil
    }

    public func deleteManualEntry(id: UUID) { ledger.deleteManualEntry(id: id) }

    public func copyableMarkdown() -> String {
        TimelineDomain.markdownReport(dayKey: selectedDayKey, entries: ledger.entries(on: selectedDayKey),
                                      calendar: calendar, legacy: legacy)
    }
}
