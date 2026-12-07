import Foundation
import os
import Testing
@testable import FlowCore

@MainActor private final class FakeRemindersSource: RemindersSource {
    var authorization = RemindersAuthorization.authorized
    var onChange: (@MainActor () -> Void)?
    var rows: [ReminderItem] = []
    var requests = 0
    var reads = 0
    var suspendNextRead = false
    var suspended: CheckedContinuation<[ReminderItem], Never>?
    func requestAccess() async { requests += 1; authorization = .authorized }
    func fetchReminders() async -> [ReminderItem] {
        reads += 1
        if suspendNextRead {
            suspendNextRead = false
            return await withCheckedContinuation { suspended = $0 }
        }
        return rows
    }
}

@MainActor private final class SpyChimePlayer: ChimePlaying {
    var sounds: [Chime] = []
    func play(_ chime: Chime) { sounds.append(chime) }
}

@MainActor private final class Fixture {
    let suite = "flow.tests." + UUID().uuidString
    let defaults: UserDefaults
    let ledger: DailyTimelineStore
    let source = FakeRemindersSource()
    let chimes = SpyChimePlayer()
    let reading: OSAllocatedUnfairLock<ClockReading>
    let store: FlowStore

    init(start: TimeInterval = 0) {
        defaults = UserDefaults(suiteName: suite)!
        reading = OSAllocatedUnfairLock(initialState: ClockReading(wallDate: Date(timeIntervalSince1970: start), awakeTime: 0))
        ledger = DailyTimelineStore(fileURL: URL.temporaryDirectory.appending(path: suite + ".json"), defaults: defaults, timeZone: .gmt)
        store = FlowStore(clock: { [reading] in reading.withLock { $0 } }, remindersSource: source,
                          chimePlayer: chimes, settingsStore: SettingsStore(defaults: defaults), timelineStore: ledger)
        store.customize(focus: 1, rest: 5)
    }

    func advance(_ seconds: Double) {
        reading.withLock { $0 = ClockReading(wallDate: $0.wallDate.addingTimeInterval(seconds), awakeTime: $0.awakeTime + seconds) }
    }

    func reachTarget() { store.startFocus(); advance(60); store.tick() }
    func cleanUp() {
        store.handleApplicationWillTerminate()
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: ledger.fileURL)
    }
}

@MainActor struct FlowStoreTests {
    @Test func cancelBeforeTargetNeverRecords() {
        let f = Fixture()
        defer { f.cleanUp() }
        for paused in [false, true] {
            f.store.startFocus()
            f.advance(30)
            if paused { f.store.pause() }
            f.store.cancelFocus()
            #expect(f.store.today == TodayStats() && !f.store.isCapsuleVisible)
        }
    }

    @Test(arguments: ["break", "finish", "quit"])
    func immediatePersistentCreditAndIdempotentSettlement(exit: String) {
        let f = Fixture()
        defer { f.cleanUp() }
        f.reachTarget()
        func disk() -> DailyTimelineStore { DailyTimelineStore(fileURL: f.ledger.fileURL, defaults: f.defaults, timeZone: .gmt) }
        #expect(disk().stats(on: "1970-01-01").count == 1)
        #expect(disk().stats(on: "1970-01-01").focusSeconds == 60)
        f.advance(37)
        switch exit {
        case "break": f.store.takeBreak(); f.store.takeBreak()
        case "finish": f.store.finishFlow(); f.store.finishFlow()
        default: f.store.handleApplicationWillTerminate(); f.store.handleApplicationWillTerminate()
        }
        f.store.handleApplicationWillTerminate()
        #expect(disk().stats(on: "1970-01-01").focusSeconds == 97)
        #expect(f.store.today.count == 1)
    }

    @Test func terminationReconcilesAnUnobservedTargetAndOnlyAddsDifferences() {
        let f = Fixture()
        defer { f.cleanUp() }
        f.store.startFocus()
        f.advance(88)
        f.store.handleApplicationWillTerminate()
        f.advance(6)
        f.store.handleApplicationWillTerminate()
        #expect(f.store.today.focusSeconds == 94 && f.store.today.count == 1)
    }

    @Test func crossMidnightAndSameDayRoundsKeepTheirOwnKeys() {
        let f = Fixture(start: 23 * 3600 + 54 * 60)
        defer { f.cleanUp() }
        f.reachTarget() // 23:55
        f.advance(600)
        f.store.tick() // The system day-change notification can arrive before the panel opens.
        #expect(f.store.phase == .flowOvertime && f.store.timeline.selectedDayKey == "1970-01-02")
        f.store.onPanelOpened()
        #expect(f.store.today.summary == nil)
        f.store.finishFlow()
        #expect(f.ledger.stats(on: "1970-01-01").focusSeconds == 660)
        #expect(f.store.today == TodayStats())
        f.reachTarget(); f.store.finishFlow(); f.reachTarget()
        #expect(f.store.today.count == 2 && f.store.today.focusSeconds == 120)
        f.store.finishFlow()
        f.store.timeline.shiftDay(by: -1)
        f.advance(86_400)
        f.store.tick() // Idle has no timer, so the day-change notification drives this refresh.
        #expect(f.store.today == TodayStats() && f.store.timeline.todayKey == "1970-01-03")
        #expect(f.store.timeline.selectedDayKey == "1970-01-01")
        #expect(f.ledger.stats(on: "1970-01-02").count == 2)
    }

    @Test func lateFirstTickDatesAchievementBeforeMidnight() {
        let f = Fixture(start: 86_310)
        defer { f.cleanUp() }
        f.store.startFocus()
        f.advance(180)
        f.store.finishFlow()
        #expect(f.store.today == TodayStats())
        #expect(f.ledger.stats(on: "1970-01-01").focusSeconds == 180)
    }

    @Test(arguments: [false, true])
    func upcomingBreakLengthLeavesFocusLocked(paused: Bool) {
        let f = Fixture()
        defer { f.cleanUp() }
        f.reachTarget()
        if paused { f.store.pause() }
        f.store.adjustUpcomingBreak(to: 10)
        f.store.customize(focus: 150, rest: 1)
        #expect(f.store.settings.focusMinutes == 1 && f.store.today.focusSeconds == 60)
        f.store.takeBreak()
        #expect(f.store.seconds == 600 && f.store.phase == .breaking)
        #expect(SettingsStore(defaults: f.defaults).value.breakMinutes == 10)
    }

    @Test(arguments: ["valid", "deleted", "completed", "downgraded", "denied"])
    func nextRoundRevalidatesOriginalSnapshot(change: String) async {
        let f = Fixture()
        defer { f.cleanUp() }
        let original = ReminderItem(id: "a", title: "原任务", priority: 1)
        f.source.rows = [original]
        await f.store.refreshReminders()?.value
        f.store.toggleReminder("a")
        f.reachTarget()
        f.source.rows[0].title = "新标题"
        if change == "completed" { f.source.rows[0].isCompleted = true }
        if change == "downgraded" { f.source.rows[0].priority = 5 }
        if change == "deleted" { f.source.rows = [] }
        if change == "denied" { f.source.authorization = .denied }
        f.source.onChange?()
        f.store.takeBreak(); f.advance(300); f.store.tick()
        #expect(f.store.sessionTasks == [original.snapshot])
        await f.store.startNextRound()
        #expect(f.store.phase == .focusing)
        #expect(f.store.sessionTasks.first?.title == (change == "valid" ? "新标题" : nil))
    }

    @Test func explicitPermissionOnlyAndLatestFetchWins() async {
        let f = Fixture()
        defer { f.cleanUp() }
        f.source.authorization = .notDetermined
        f.store.onPanelOpened()
        #expect(f.source.requests == 0 && f.source.reads == 0)
        await f.store.connectReminders()
        #expect(f.source.requests == 1 && f.store.authorization == .authorized)
        f.source.suspendNextRead = true
        let old = f.store.refreshReminders()
        while f.source.suspended == nil { await Task.yield() }
        f.source.rows = [ReminderItem(id: "new", title: "当前", priority: 4)]
        await f.store.refreshReminders()?.value
        f.source.suspended?.resume(returning: [])
        await old?.value
        #expect(f.store.reminders.map(\.id) == ["new"] && !f.store.isLoadingReminders)
        f.store.toggleReminder("new"); f.store.toggleReminder("new")
        #expect(f.store.selectedIDs.isEmpty)
        f.source.authorization = .denied
        f.store.onPanelOpened()
        #expect(f.store.reminders.isEmpty && f.store.authorization == .denied)
    }

    @Test func muteGatesBothChimesAndPersists() {
        let f = Fixture()
        defer { f.cleanUp() }
        for muted in [true, false] {
            f.store.toggleMute()
            #expect(SettingsStore(defaults: f.defaults).value.isMuted == muted)
            f.reachTarget(); f.store.takeBreak(); f.advance(300); f.store.tick(); f.store.dismissBreak()
            #expect(f.chimes.sounds == (muted ? [] : [.focusReached, .breakFinished]))
        }
    }

    @Test func parallelSelectionEditingDuringOvertimeAndRevalidation() async throws {
        let f = Fixture()
        defer { f.cleanUp() }
        f.source.rows = ["a", "b", "c", "d"].map { ReminderItem(id: $0, title: $0, priority: 1) }
        await f.store.refreshReminders()?.value
        for id in ["b", "a", "d"] { #expect(f.store.toggleReminder(id)) }
        #expect(!f.store.toggleReminder("c"))
        f.store.startFocus()
        #expect(f.store.sessionTasks.map(\.id) == ["b", "a", "d"])
        f.store.removeTask("a")
        #expect(f.store.addLabel(" 笔记 "))
        #expect(!f.store.addLabel("满"))
        f.advance(75)
        f.store.tick()
        let entry = try #require(f.ledger.entries(on: "1970-01-01").first)
        #expect(entry.tasks.map(\.title) == ["b", "d", "笔记"])
        f.store.removeTask("d")
        #expect(f.store.toggleReminder("c"))
        #expect(f.ledger.entries(on: entry.dayKey).first?.tasks == f.store.sessionTasks)
        f.store.timeline.updateEntryWeights(id: entry.id, weights: [5, 3, 2])
        f.store.takeBreak()
        #expect(f.ledger.entry(entry.id)?.allocatedSeconds == [38, 22, 15])
        f.source.rows[1].priority = 5
        f.advance(300)
        f.store.tick()
        await f.store.startNextRound()
        #expect(f.store.sessionTasks.map(\.id) == ["c"])
    }

    @Test func partialIsShownInReviewAndNeverInCompletedSummary() {
        let f = Fixture()
        defer { f.cleanUp() }
        f.store.selectPreset(.short)
        f.store.startFocus()
        f.advance(300)
        f.store.handleApplicationWillTerminate()
        f.store.handleApplicationWillTerminate()
        #expect(f.store.today.count == 0)
        #expect(f.store.timeline.totalRecordedSeconds == 300)
        #expect(f.store.timeline.displayItems.count == 1)
    }
}
