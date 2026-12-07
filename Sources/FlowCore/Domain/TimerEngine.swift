import Foundation

/// A reading reconciles a whole interval, including missed ticks. Fractional seconds
/// are retained through pauses and across the focus/overtime boundary.
public struct TimerEngine: Sendable {
    public private(set) var phase: FlowPhase = .idle
    public private(set) var plannedFocusSeconds = 0
    public private(set) var plannedBreakSeconds = 0
    public private(set) var sessionID: UUID?
    private var sessionStartedAt: Date?
    private var anchor: ClockReading?
    private var elapsedAtAnchor: TimeInterval = 0
    private var elapsed: TimeInterval = 0
    private var targetDayDate: Date?
    private var settledOvertimeSeconds = 0

    public init() {}

    public var needsTicking: Bool { phase.stage != nil && !phase.isPaused }

    public var displayedSeconds: Int {
        switch phase.stage {
        case .focusing: max(0, plannedFocusSeconds - Int(elapsed))
        case .flowOvertime: Int(elapsed)
        case .breaking: max(0, plannedBreakSeconds - Int(elapsed))
        case nil: 0
        }
    }

    @discardableResult
    public mutating func startFocus(seconds: Int, at now: ClockReading) -> [TimerEvent] {
        guard phase == .idle || phase == .breakCompleted else { return [] }
        self = Self()
        sessionID = UUID()
        sessionStartedAt = now.wallDate
        plannedFocusSeconds = max(1, seconds)
        begin(.focusing, at: now)
        return []
    }

    @discardableResult
    public mutating func tick(at now: ClockReading) -> [TimerEvent] {
        guard let anchor else { return [] }
        let interval = phase == .breaking
            ? now.wallDate.timeIntervalSince(anchor.wallDate)
            : now.awakeTime - anchor.awakeTime
        elapsed = max(0, elapsedAtAnchor + interval)
        switch phase {
        case .focusing where elapsed >= Double(plannedFocusSeconds):
            let extra = elapsed - Double(plannedFocusSeconds)
            let reached = now.wallDate.addingTimeInterval(-extra)
            targetDayDate = reached
            begin(.flowOvertime, at: now, elapsed: extra)
            guard let sessionID, let sessionStartedAt else { return [] }
            return [.focusTargetReached(sessionID: sessionID, startedAt: sessionStartedAt, reachedAt: reached,
                                        plannedFocusSeconds: plannedFocusSeconds)]
        case .breaking where elapsed >= Double(plannedBreakSeconds):
            phase = .breakCompleted
            self.anchor = nil
            return [.breakFinished]
        default:
            return []
        }
    }

    @discardableResult
    public mutating func pause(at now: ClockReading) -> [TimerEvent] {
        let events = tick(at: now)
        guard needsTicking, let stage = phase.stage else { return events }
        phase = .paused(stage)
        anchor = nil
        return events
    }

    @discardableResult
    public mutating func resume(at now: ClockReading) -> [TimerEvent] {
        guard case let .paused(stage) = phase else { return [] }
        switch stage {
        case .focusing: begin(.focusing, at: now, elapsed: elapsed)
        case .flowOvertime: begin(.flowOvertime, at: now, elapsed: elapsed)
        case .breaking: begin(.breaking, at: now, elapsed: elapsed)
        }
        return []
    }

    @discardableResult
    public mutating func cancelFocus(at now: ClockReading) -> [TimerEvent] {
        var events = tick(at: now)
        if phase.stage == .focusing { events += endPartial(at: now) }
        return events
    }

    @discardableResult
    public mutating func startBreak(seconds: Int, at now: ClockReading) -> [TimerEvent] {
        var events = tick(at: now)
        guard phase.stage == .flowOvertime else { return events }
        events += settleOvertime(at: now)
        plannedBreakSeconds = max(1, seconds)
        begin(.breaking, at: now)
        return events
    }

    @discardableResult
    public mutating func finishFlow(at now: ClockReading) -> [TimerEvent] {
        var events = tick(at: now)
        guard phase.stage == .flowOvertime else { return events }
        events += settleOvertime(at: now)
        self = Self()
        return events
    }

    @discardableResult
    public mutating func settleForTermination(at now: ClockReading) -> [TimerEvent] {
        let events = tick(at: now)
        if phase.stage == .focusing { return events + endPartial(at: now) }
        return events + settleOvertime(at: now)
    }

    @discardableResult
    public mutating func skipBreak(at now: ClockReading) -> [TimerEvent] {
        let events = tick(at: now)
        if phase.stage == .breaking { self = Self() }
        return events
    }

    @discardableResult
    public mutating func dismissBreak(at now: ClockReading) -> [TimerEvent] {
        guard phase == .breakCompleted else { return [] }
        self = Self()
        return []
    }

    private mutating func begin(_ phase: FlowPhase, at now: ClockReading, elapsed: TimeInterval = 0) {
        self.phase = phase
        self.elapsed = elapsed
        elapsedAtAnchor = elapsed
        anchor = now
    }

    private mutating func endPartial(at now: ClockReading) -> [TimerEvent] {
        defer { self = Self() }
        guard let sessionID, let sessionStartedAt, elapsed >= 300 else { return [] }
        return [.partialFocusEnded(sessionID: sessionID, startedAt: sessionStartedAt, endedAt: now.wallDate,
                                   activeSeconds: Int(elapsed), plannedSeconds: plannedFocusSeconds)]
    }

    private mutating func settleOvertime(at now: ClockReading) -> [TimerEvent] {
        guard phase.stage == .flowOvertime, let targetDayDate, let sessionID else { return [] }
        let total = Int(elapsed)
        let delta = total - settledOvertimeSeconds
        guard delta > 0 else { return [] }
        settledOvertimeSeconds = total
        return [.flowOvertimeSettled(sessionID: sessionID, deltaSeconds: delta, settledAt: now.wallDate, targetDayDate: targetDayDate)]
    }
}
