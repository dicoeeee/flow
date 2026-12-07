import Foundation

public struct ClockReading: Equatable, Sendable {
    public let wallDate: Date
    public let awakeTime: TimeInterval

    public init(wallDate: Date, awakeTime: TimeInterval) {
        self.wallDate = wallDate
        self.awakeTime = awakeTime
    }

    public static func live() -> Self {
        Self(wallDate: Date(), awakeTime: ProcessInfo.processInfo.systemUptime)
    }
}

public enum ActivePhase: Equatable, Sendable {
    case focusing, flowOvertime, breaking
}

public enum FlowPhase: Equatable, Sendable {
    case idle, focusing, flowOvertime, breaking, breakCompleted
    case paused(ActivePhase)

    public var stage: ActivePhase? {
        switch self {
        case .focusing: .focusing
        case .flowOvertime: .flowOvertime
        case .breaking: .breaking
        case .paused(let previous): previous
        case .idle, .breakCompleted: nil
        }
    }

    public var isPaused: Bool {
        if case .paused = self { return true }
        return false
    }

    public var label: String {
        switch self {
        case .idle: "Flow"
        case .focusing: "专注中"
        case .flowOvertime: "心流延展"
        case .breaking: "休息中"
        case .paused: "已暂停"
        case .breakCompleted: "休息结束"
        }
    }
}

public enum DurationPreset: Int, CaseIterable, Sendable {
    case short = 25, medium = 45, long = 60

    public var breakMinutes: Int {
        switch self {
        case .short: 5
        case .medium: 10
        case .long: 15
        }
    }
}

public enum TimerEvent: Equatable, Sendable {
    case focusTargetReached(sessionID: UUID, startedAt: Date, reachedAt: Date, plannedFocusSeconds: Int)
    case flowOvertimeSettled(sessionID: UUID, deltaSeconds: Int, settledAt: Date, targetDayDate: Date)
    case partialFocusEnded(sessionID: UUID, startedAt: Date, endedAt: Date, activeSeconds: Int, plannedSeconds: Int)
    case breakFinished
}

public enum Chime: Equatable, Sendable {
    case focusReached, breakFinished
}

@MainActor public protocol ChimePlaying: AnyObject {
    func play(_ chime: Chime)
}

public struct TodayStats: Codable, Equatable, Sendable {
    public var count = 0
    public var focusSeconds = 0

    public init() {}

    public var summary: String? {
        guard count > 0 else { return nil }
        let minutes = focusSeconds / 60
        let hours = minutes / 60
        let remainder = minutes % 60
        let duration = hours == 0 ? "\(minutes) 分钟"
            : "\(hours) 小时" + (remainder == 0 ? "" : " \(remainder) 分")
        return "今日 \(count) 次专注 · 共 \(duration)心流"
    }
}

public func clockText(seconds: Int, overtime: Bool) -> String {
    let seconds = max(0, seconds)
    return (overtime ? "+" : "") + String(format: "%02d:%02d", seconds / 60, seconds % 60)
}
