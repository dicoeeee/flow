import Foundation

@MainActor @Observable public final class FlowStore {
    public private(set) var phase: FlowPhase = .idle
    public private(set) var seconds = 0
    public private(set) var progress: Double = 1
    public private(set) var settings: FlowSettings
    public private(set) var today: TodayStats
    public private(set) var sessionTasks: [TimelineTask] = []
    public private(set) var selectedIDs: [String] = []
    public let timeline: TimelineReviewStore
    public private(set) var authorization: RemindersAuthorization
    public private(set) var reminders: [ReminderItem] = []
    public private(set) var isLoadingReminders = false
    public private(set) var isRequestingAccess = false
    public var isCapsuleVisible: Bool { phase != .idle }

    private let clock: @Sendable () -> ClockReading
    private let source: any RemindersSource
    private let chimes: any ChimePlaying
    private let preferences: SettingsStore
    private let ledger: DailyTimelineStore
    @ObservationIgnored private var engine = TimerEngine()
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var currentDay: String
    @ObservationIgnored private var round = 0

    public init(clock: @escaping @Sendable () -> ClockReading = ClockReading.live,
                remindersSource: any RemindersSource, chimePlayer: any ChimePlaying,
                settingsStore: SettingsStore = SettingsStore(), timelineStore: DailyTimelineStore = DailyTimelineStore()) {
        self.clock = clock
        source = remindersSource
        chimes = chimePlayer
        preferences = settingsStore
        ledger = timelineStore
        timeline = TimelineReviewStore(ledger: timelineStore, clock: clock)
        settings = settingsStore.value
        let day = timelineStore.dayKey(for: clock().wallDate)
        currentDay = day
        today = timelineStore.stats(on: day)
        authorization = remindersSource.authorization
        ledger.onChange = { [weak self] in
            guard let self else { return }
            self.today = self.ledger.stats(on: self.currentDay)
            self.timeline.reload()
            if let id = self.engine.sessionID, let entry = self.ledger.entry(id), self.phase.stage == .flowOvertime {
                self.sessionTasks = entry.tasks
                self.selectedIDs = entry.tasks.compactMap(\.reminderID)
            }
        }
        source.onChange = { [weak self] in self?.refreshReminders() }
    }

    deinit {
        ticker?.cancel()
        refreshTask?.cancel()
    }

    public func startFocus() {
        guard phase == .idle else { return }
        beginRound(with: selectedIDs)
    }

    public func startNextRound() async {
        guard phase == .breakCompleted else { return }
        let completedRound = round
        let priorIDs = sessionTasks.compactMap(\.reminderID)
        if !priorIDs.isEmpty {
            refreshReminders()
            // A newer EventKit notification can supersede the fetch we just started.
            while let pending = refreshTask { await pending.value }
        }
        guard !Task.isCancelled, phase == .breakCompleted, round == completedRound else { return }
        beginRound(with: priorIDs)
    }

    private func beginRound(with ids: [String]) {
        round += 1
        sessionTasks = ids.compactMap { id in reminders.first { $0.id == id }?.snapshot }
        selectedIDs = sessionTasks.compactMap(\.reminderID)
        let duration = settings.focusMinutes * 60
        update { $0.startFocus(seconds: duration, at: $1) }
    }

    public func tick() { update { $0.tick(at: $1) } }
    public func pause() { update { $0.pause(at: $1) } }
    public func resume() { update { $0.resume(at: $1) } }
    public func cancelFocus() { update { $0.cancelFocus(at: $1) } }
    public func finishFlow() { update { $0.finishFlow(at: $1) } }
    public func skipBreak() { update { $0.skipBreak(at: $1) } }
    public func dismissBreak() { update { $0.dismissBreak(at: $1) } }
    public func takeBreak() {
        let duration = settings.breakMinutes * 60
        update { $0.startBreak(seconds: duration, at: $1) }
    }

    public func handleApplicationWillTerminate() {
        ledger.retryPendingWrite()
        update { $0.settleForTermination(at: $1) }
        ticker?.cancel()
        ticker = nil
    }

    private func update(_ action: (inout TimerEngine, ClockReading) -> [TimerEvent]) {
        let now = clock()
        let events = action(&engine, now)
        let day = ledger.dayKey(for: now.wallDate)
        if day != currentDay {
            currentDay = day
            today = ledger.stats(on: day)
            timeline.dayChanged(to: now.wallDate)
        }
        for event in events {
            ledger.record(event, tasks: sessionTasks)
            if !settings.isMuted {
                if case .focusTargetReached = event { chimes.play(.focusReached) }
                if case .breakFinished = event { chimes.play(.breakFinished) }
            }
        }
        if phase != engine.phase {
            phase = engine.phase
            if phase == .idle {
                sessionTasks = []
                selectedIDs = selectedIDs.filter { id in reminders.contains { $0.id == id } }
            }
        }
        let displayed = engine.displayedSeconds
        if displayed != seconds { seconds = displayed }
        let total = phase.stage == .breaking ? engine.plannedBreakSeconds : engine.plannedFocusSeconds
        let fraction = phase.stage == .flowOvertime || phase.stage == nil ? 1
            : Double(displayed) / Double(max(1, total))
        if progress != fraction { progress = fraction }
        if !engine.needsTicking {
            ticker?.cancel()
            ticker = nil
        } else if ticker == nil {
            ticker = Task { [weak self] in
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(1), tolerance: .milliseconds(25)) }
                    catch { return }
                    guard let self, !Task.isCancelled else { return }
                    self.tick()
                }
            }
        }
    }

    public func onPanelOpened() {
        ledger.retryPendingWrite()
        tick()
        refreshReminders()
    }

    public func selectPreset(_ preset: DurationPreset) {
        guard phase == .idle else { return }
        preferences.use(preset)
        settings = preferences.value
    }

    public func customize(focus: Int, rest: Int) {
        guard phase == .idle else { return }
        preferences.customize(focus: focus, rest: rest)
        settings = preferences.value
    }

    public func adjustUpcomingBreak(to minutes: Int) {
        guard phase.stage == .flowOvertime else { return }
        preferences.customize(focus: settings.focusMinutes, rest: minutes)
        settings = preferences.value
    }

    public func toggleMute() {
        preferences.setMuted(!settings.isMuted)
        settings = preferences.value
    }

    public func rememberAnchor(_ anchor: CapsuleAnchor) {
        preferences.setAnchor(anchor)
        settings = preferences.value
    }

    public var canEditSessionTasks: Bool { phase.stage == .focusing || phase.stage == .flowOvertime }

    @discardableResult public func toggleReminder(_ id: String) -> Bool {
        guard let item = reminders.first(where: { $0.id == id }) else { return false }
        if phase == .idle {
            if selectedIDs.contains(id) { selectedIDs.removeAll { $0 == id } }
            else if selectedIDs.count < 3 { selectedIDs.append(id) }
            else { return false }
        } else if canEditSessionTasks {
            if sessionTasks.contains(where: { $0.id == id }) { removeTask(id) }
            else { return appendTask(item.snapshot) }
        } else { return false }
        return true
    }

    @discardableResult public func addLabel(_ title: String) -> Bool { appendTask(TimelineTask(title: title)) }

    private func appendTask(_ task: TimelineTask) -> Bool {
        guard canEditSessionTasks, sessionTasks.count < 3,
              let clean = TimelineDomain.cleanTasks([task]).first else { return false }
        sessionTasks.append(clean)
        synchronizeTasks()
        return true
    }

    public func removeTask(_ id: String) {
        guard canEditSessionTasks else { return }
        sessionTasks.removeAll { $0.id == id }
        synchronizeTasks()
    }

    private func synchronizeTasks() {
        selectedIDs = sessionTasks.compactMap(\.reminderID)
        if phase.stage == .flowOvertime, let id = engine.sessionID { ledger.updateTasks(id: id, tasks: sessionTasks) }
    }

    public func connectReminders() async {
        guard source.authorization == .notDetermined, !isRequestingAccess else { return }
        isRequestingAccess = true
        await source.requestAccess()
        isRequestingAccess = false
        await refreshReminders()?.value
    }

    @discardableResult public func refreshReminders() -> Task<Void, Never>? {
        refreshTask?.cancel()
        refreshTask = nil
        authorization = source.authorization
        guard authorization == .authorized else {
            reminders = []
            if phase == .idle { selectedIDs = [] }
            isLoadingReminders = false
            return nil
        }
        isLoadingReminders = true
        let task = Task { [weak self, source] in
            let items = await source.fetchReminders()
            guard !Task.isCancelled, let self else { return }
            self.authorization = source.authorization
            self.reminders = self.authorization == .authorized ? filterAndSortHighPriority(items) : []
            if self.phase == .idle { self.selectedIDs = self.selectedIDs.filter { id in self.reminders.contains { $0.id == id } } }
            self.isLoadingReminders = false
            self.refreshTask = nil
        }
        refreshTask = task
        return task
    }
}
