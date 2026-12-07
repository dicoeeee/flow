import Foundation
import Testing
@testable import FlowCore

struct RemindersAndSettingsTests {
    @Test func onlyIncompleteHighPrioritiesRemainInStableDueOrder() {
        let early = Date(timeIntervalSince1970: 12)
        let late = early.addingTimeInterval(60)
        let items = [
            ReminderItem(id: "z", title: "Z", priority: 1),
            ReminderItem(id: "later", title: "A", dueDate: late, priority: 4),
            ReminderItem(id: "b", title: "B", dueDate: early, priority: 2),
            ReminderItem(id: "a2", title: "A", dueDate: early, priority: 3),
            ReminderItem(id: "a1", title: "A", dueDate: early, priority: 4),
            ReminderItem(id: "x", title: "X", priority: 1),
            ReminderItem(id: "done", title: "A", priority: 1, isCompleted: true)
        ] + [-1, 0, 5, 9].map { ReminderItem(id: String($0), title: "A", priority: $0) }
        #expect(filterAndSortHighPriority(items).map(\.id) == ["a1", "a2", "b", "later", "x", "z"])
    }

    @Test func dueHintsOnlyFlagTodayAndPastDays() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let now = Date(timeIntervalSince1970: 200_000)
        var item = ReminderItem(id: "1", title: "A", priority: 2)
        #expect(item.dueHint(on: now, calendar: calendar) == nil)
        item.dueDate = now.addingTimeInterval(-30)
        #expect(item.dueHint(on: now, calendar: calendar) == "今天")
        item.dueDate = now.addingTimeInterval(-86_400)
        #expect(item.dueHint(on: now, calendar: calendar) == "已逾期")
        item.dueDate = now.addingTimeInterval(86_400)
        #expect(item.dueHint(on: now, calendar: calendar) == nil)
    }

    @MainActor @Test func defaultsPresetsBoundsAndAnchorRoundTrip() {
        let name = "flow.settings.tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let store = SettingsStore(defaults: defaults)
        #expect(store.value.preset == .short && !store.value.isMuted && store.value.capsuleAnchor == nil)
        for preset in DurationPreset.allCases {
            store.use(preset)
            #expect(store.value.focusMinutes == preset.rawValue && store.value.breakMinutes == preset.breakMinutes)
            #expect(SettingsStore(defaults: defaults).value.preset == preset)
        }
        store.customize(focus: -5, rest: 99)
        #expect(store.value.focusMinutes == 1 && store.value.breakMinutes == 60)
        store.customize(focus: 300, rest: 0)
        #expect(store.value.focusMinutes == 180 && store.value.breakMinutes == 1)
        store.setMuted(true)
        let area = DisplayArea(id: 5, visibleFrame: CGRect(x: 0, y: 0, width: 900, height: 700))
        let anchor = CapsulePlacement.anchor(for: CGRect(x: 10, y: 20, width: 110, height: 42), in: area)
        store.setAnchor(anchor)
        #expect(SettingsStore(defaults: defaults).value == store.value)
        #expect(store.value.isCustom && store.value.preset == nil)
    }

    @Test func copyForMinutesHoursAndOvertime() {
        var stats = TodayStats()
        #expect(stats.summary == nil)
        stats.count = 1; stats.focusSeconds = 28 * 60 + 59
        #expect(stats.summary == "今日 1 次专注 · 共 28 分钟心流")
        stats.count = 2; stats.focusSeconds = 3600
        #expect(stats.summary == "今日 2 次专注 · 共 1 小时心流")
        stats.count = 3; stats.focusSeconds = 6120
        #expect(stats.summary == "今日 3 次专注 · 共 1 小时 42 分心流")
        #expect(clockText(seconds: 193, overtime: true) == "+03:13")
        #expect(clockText(seconds: 180 * 60, overtime: false) == "180:00")
    }
}
