import Foundation
import Testing
@testable import FlowCore

@MainActor struct TimelineTests {
    private let day = "2026-12-02"
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }
    private var midnight: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 2))! }
    private func at(_ seconds: Int) -> Date { midnight.addingTimeInterval(Double(seconds)) }

    private func entry(_ start: Int, _ end: Int, tasks: [String] = [], weights: [Double]? = nil) -> TimelineEntry {
        TimelineEntry(id: UUID(), dayKey: day, kind: .completedFocus, startedAt: at(start), endedAt: at(end),
                      activeSeconds: end-start, plannedSeconds: end-start, overtimeSeconds: 0,
                      tasks: tasks.map { TimelineTask(title: $0) }, weights: weights)
    }

    @Test func gapsUseUnionOfCoveredIntervalsAndFifteenMinuteBoundary() {
        let records = [entry(0, 2400), entry(30, 300), entry(3299, 3500), entry(4400, 4500)]
        let items = TimelineDomain.buildTimelineItems(entries: records.reversed())
        let gaps = items.compactMap { if case let .gap(gap) = $0 { return gap }; return nil }
        #expect(gaps == [TimelineGap(startedAt: at(3500), endedAt: at(4400))])
        #expect(items.count == 5)
    }

    @Test func integerConservationAndStableRemainders() {
        let allocate = TimelineDomain.allocateSeconds(total:count:weights:)
        for n in 1...3 {
            for total in Array(0...400) + [1007, 5401, 10903, Int.max] {
                for weights in [nil, Array(repeating: 1.0, count: n), Array([7.0, 4.25, 2.0].prefix(n))] {
                    let parts = allocate(total, n, weights)
                    #expect(parts.count == n && parts.allSatisfy { $0 >= 0 })
                    #expect(parts.reduce(0, +) == total)
                }
            }
        }
        #expect(allocate(101, 3, nil) == [34, 34, 33])
        #expect(allocate(101, 2, [7, 3]) == [71, 30])
        #expect(allocate(901, 2, [8, 2]) == [721, 180])
        #expect(allocate(151, 3, [5, 3, 2]) == [76, 45, 30])
        #expect(allocate(10, 2, [.nan, 2]) == [5, 5])
    }

    @Test func dragSnapsOnlyAdjacentTasksWithMinimumAndShortRemainders() {
        #expect(TimelineDomain.movingBoundary(0, to: 0.7, in: [600, 600, 600]) == [1140, 60, 600])
        #expect(TimelineDomain.movingBoundary(1, to: 0.72, in: [600, 600, 601]) == [600, 600, 601])
        #expect(TimelineDomain.movingBoundary(0, to: 0.62, in: [200, 201]) == [240, 161])
        #expect(TimelineDomain.movingBoundary(0, to: 0, in: [32, 33]) == [1, 64])
    }

    @Test func shortThreeTaskRecordingRetainsMinuteSnappingOnBothDividers() {
        let original = [1, 60, 7]
        #expect(TimelineDomain.movingBoundary(0, to: 20.0 / 68, in: original) == original)
        let first = TimelineDomain.movingBoundary(0, to: 41.0 / 68, in: original)
        #expect(first == [60, 1, 7])
        let second = TimelineDomain.movingBoundary(1, to: 17.0 / 68, in: original)
        #expect(second == [1, 1, 66])
        #expect(first.reduce(0, +) == 68 && second.reduce(0, +) == 68)
    }

    @Test func bucketsMergeNormalizedTitlesAndCountEachIntervalOnce() {
        let entries = [entry(0, 101, tasks: ["AI", "设计"]), entry(150, 180, tasks: ["ＡＩ"]), entry(200, 260)]
        let buckets = TimelineDomain.aggregateByTask(entries: entries)
        #expect(buckets.map(\.seconds) == [81, 60, 50])
        #expect(buckets[0].segments == 2 && buckets[0].parallel)
        #expect(buckets[1].title == "自由专注" && !buckets[1].parallel)
        #expect(buckets.reduce(0) { $0 + $1.seconds } == 191)
    }

    @Test func failedManualSaveCanRetryAndRepeatedSettlementIsIdempotent() throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "timeline.json")
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let ledger = DailyTimelineStore(fileURL: url, defaults: defaults, timeZone: .gmt)
        // A regular file in place of the parent makes the atomic write fail deterministically.
        try Data().write(to: directory)
        let task = TimelineTask(title: "计划")
        #expect(!ledger.writeManual(id: nil, start: at(900), end: at(1200), tasks: [task]))
        #expect(ledger.entries(on: day).isEmpty && ledger.storageIssue != nil)
        try FileManager.default.removeItem(at: directory)
        #expect(ledger.writeManual(id: nil, start: at(900), end: at(1200), tasks: [task]))
        let id = UUID()
        ledger.record(.focusTargetReached(sessionID: id, startedAt: at(1800), reachedAt: at(3300),
                                         plannedFocusSeconds: 1500), tasks: [])
        let settlement = TimerEvent.flowOvertimeSettled(sessionID: id, deltaSeconds: 25,
                                                         settledAt: at(3325), targetDayDate: at(3300))
        ledger.record(settlement, tasks: [])
        ledger.record(settlement, tasks: [])
        #expect(ledger.entry(id)?.activeSeconds == 1525)
        #expect(ledger.storageIssue == nil)
    }

    @Test func historyNavigationPersistenceBoundariesAndOldAggregates() throws {
        let suite = UUID().uuidString, url = URL.temporaryDirectory.appending(path: suite + ".json")
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        var old = TodayStats()
        old.count = 2; old.focusSeconds = 3000
        defaults.set(try JSONEncoder().encode(old), forKey: "flow.stats." + day)
        let store = DailyTimelineStore(fileURL: url, defaults: defaults, timeZone: .gmt)
        let instant = ClockReading(wallDate: at(40_000), awakeTime: 500)
        let review = TimelineReviewStore(ledger: store, clock: { instant })
        store.onChange = { [weak review] in review?.reload() }
        #expect(review.dayLabel == "今天" && !review.canGoForwardDay && review.stats == old)
        review.shiftDay(by: -1)
        #expect(review.dayLabel == "昨天" && review.canGoForwardDay && review.totalRecordedSeconds == 0)
        review.shiftDay(by: 2)
        #expect(review.selectedDayKey == day)
        let task = TimelineTask(title: "设计")
        #expect(review.addManualEntry(startedAt: at(-60), endedAt: at(60), tasks: [task]) == nil)
        let manual = try #require(store.entries(on: day).first)
        #expect(manual.startedAt == midnight && manual.activeSeconds == 60)
        #expect(review.addManualEntry(startedAt: at(59), endedAt: at(100), tasks: [task]) != nil)
        #expect(review.addManualEntry(startedAt: at(90), endedAt: at(60), tasks: [task]) != nil)
        #expect(review.addManualEntry(startedAt: at(86_280), endedAt: at(87_000), tasks: [task]) == nil)
        #expect(store.entries(on: day).last?.endedAt == at(86_340))
        let focus = UUID(), partial = UUID()
        store.record(.focusTargetReached(sessionID: focus, startedAt: at(3600), reachedAt: at(5100),
                                        plannedFocusSeconds: 1500), tasks: [task, TimelineTask(title: "复核")])
        store.record(.flowOvertimeSettled(sessionID: focus, deltaSeconds: 301, settledAt: at(5401), targetDayDate: at(5100)), tasks: [])
        store.record(.partialFocusEnded(sessionID: partial, startedAt: at(5700), endedAt: at(6000),
                                       activeSeconds: 300, plannedSeconds: 1500), tasks: [])
        review.updateEntryTasks(id: partial, tasks: [task])
        review.updateEntryTasks(id: partial, tasks: [])
        for id in [manual.id, partial, focus] { review.deleteManualEntry(id: id) }
        #expect(store.entry(manual.id) == nil && store.entry(partial) != nil && store.entry(focus) != nil)
        #expect(review.stats.count == 3 && review.stats.focusSeconds == 4801)
        let restored = DailyTimelineStore(fileURL: url, defaults: defaults, timeZone: .gmt)
        #expect(restored.stats(on: day) == review.stats)
        #expect(restored.entries(on: day) == store.entries(on: day))
        let markdown = review.copyableMarkdown()
        for text in ["# 2026-12-02 时间回顾", "当日总览", "事项分布", "旧版汇总", "含并行分摊", "时间线", "延展 +5 分 1 秒", "片段 · 自由专注", "补充 · 设计"] {
            #expect(markdown.contains(text))
        }
    }
}
