import Foundation
import Testing
@testable import FlowCore

struct TimerEngineTests {
    private func time(_ awake: Double, wall: Double? = nil) -> ClockReading {
        ClockReading(wallDate: Date(timeIntervalSince1970: wall ?? awake), awakeTime: awake)
    }

    @Test func fullCycleEmitsEachBoundaryOnce() {
        var engine = TimerEngine()
        #expect(!engine.needsTicking)
        engine.startFocus(seconds: 60, at: time(0))
        #expect(engine.phase == .focusing && engine.needsTicking)
        #expect(engine.tick(at: time(60)) == [.focusTargetReached(sessionID: engine.sessionID!, startedAt: time(0).wallDate, reachedAt: time(60).wallDate, plannedFocusSeconds: 60)])
        #expect(engine.tick(at: time(60)).isEmpty)
        #expect(engine.phase == .flowOvertime && engine.displayedSeconds == 0)
        #expect(engine.startBreak(seconds: 20, at: time(64)) == [.flowOvertimeSettled(sessionID: engine.sessionID!, deltaSeconds: 4, settledAt: time(64).wallDate, targetDayDate: time(60).wallDate)])
        #expect(engine.phase == .breaking && engine.displayedSeconds == 20)
        #expect(engine.tick(at: time(84)) == [.breakFinished])
        #expect(engine.phase == .breakCompleted && !engine.needsTicking)
        #expect(engine.tick(at: time(85)).isEmpty)
        engine.startFocus(seconds: 120, at: time(86))
        #expect(engine.phase == .focusing && engine.displayedSeconds == 120)
    }

    @Test func delayedTickPreservesActualTargetDateAndOvershoot() {
        var engine = TimerEngine()
        engine.startFocus(seconds: 1500, at: time(0))
        let events = engine.tick(at: time(1630))
        #expect(events == [.focusTargetReached(sessionID: engine.sessionID!, startedAt: time(0).wallDate, reachedAt: time(1500).wallDate, plannedFocusSeconds: 1500)])
        #expect(engine.displayedSeconds == 130)
    }

    @Test func sleepOnlyConsumesBreakTime() {
        var engine = TimerEngine()
        engine.startFocus(seconds: 60, at: time(0))
        engine.tick(at: time(0, wall: 3600))
        #expect(engine.displayedSeconds == 60 && engine.phase == .focusing)
        let target = time(60, wall: 3660)
        #expect(engine.tick(at: target) == [.focusTargetReached(sessionID: engine.sessionID!, startedAt: time(0).wallDate, reachedAt: target.wallDate, plannedFocusSeconds: 60)])
        engine.tick(at: time(60, wall: 7260))
        #expect(engine.displayedSeconds == 0)
        engine.startBreak(seconds: 300, at: time(60, wall: 7260))
        #expect(engine.tick(at: time(60, wall: 10860)) == [.breakFinished])
    }

    @Test func pausesRetainFractionsAndExcludeUnboundedGapsInAllStages() {
        var engine = TimerEngine()
        engine.startFocus(seconds: 60, at: time(0))
        engine.pause(at: time(10.5))
        #expect(engine.phase == .paused(.focusing) && !engine.needsTicking)
        engine.tick(at: time(1000))
        #expect(engine.displayedSeconds == 50)
        engine.resume(at: time(1000))
        engine.pause(at: time(1050))
        #expect(engine.phase == .paused(.flowOvertime))
        engine.resume(at: time(2000))
        engine.tick(at: time(2002.5))
        #expect(engine.displayedSeconds == 3)
        engine.startBreak(seconds: 30, at: time(2003))
        engine.pause(at: time(2003, wall: 2013.5))
        #expect(engine.phase == .paused(.breaking))
        engine.tick(at: time(3000))
        #expect(engine.displayedSeconds == 20)
        engine.resume(at: time(3000))
        #expect(engine.tick(at: time(3000, wall: 3019.5)) == [.breakFinished])
    }

    @Test func shortcutsCannotLeaveUnfinishedFocus() {
        var engine = TimerEngine()
        engine.startFocus(seconds: 60, at: time(0))
        engine.startBreak(seconds: 30, at: time(12))
        engine.finishFlow(at: time(13))
        #expect(engine.phase == .focusing)
        engine.pause(at: time(14))
        engine.startBreak(seconds: 30, at: time(100))
        engine.skipBreak(at: time(100))
        engine.dismissBreak(at: time(100))
        #expect(engine.phase == .paused(.focusing))
        #expect(engine.cancelFocus(at: time(101)).isEmpty)
        #expect(engine.phase == .idle)
    }

    @Test func lateCancelCannotDiscardAchievedRound() {
        var engine = TimerEngine()
        engine.startFocus(seconds: 60, at: time(0))
        #expect(engine.cancelFocus(at: time(61)).count == 1)
        #expect(engine.phase == .flowOvertime && engine.displayedSeconds == 1)
        engine.pause(at: time(65))
        #expect(engine.startBreak(seconds: 300, at: time(100)).count == 1)
        #expect(engine.phase == .breaking && engine.displayedSeconds == 300)
        engine.skipBreak(at: time(101))
        #expect(engine.phase == .idle)
    }

    @Test(arguments: [299.9, 300, 730], [false, true])
    func partialCountsOnlyAwakeSecondsOnce(awake: Double, quit: Bool) {
        var engine = TimerEngine()
        engine.startFocus(seconds: 1500, at: time(0))
        let id = engine.sessionID!
        engine.pause(at: time(awake, wall: 3600 + awake))
        let end = time(awake + 90, wall: 7200 + awake)
        let events = quit ? engine.settleForTermination(at: end) : engine.cancelFocus(at: end)
        let expected: [TimerEvent] = awake < 300 ? [] : [.partialFocusEnded(sessionID: id, startedAt: time(0).wallDate,
            endedAt: end.wallDate, activeSeconds: Int(awake), plannedSeconds: 1500)]
        #expect(events == expected)
        #expect(engine.cancelFocus(at: end).isEmpty)
        #expect(engine.settleForTermination(at: end).isEmpty)
    }
}
