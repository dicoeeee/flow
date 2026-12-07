import AppKit
import EventKit
import FlowCore

@MainActor final class EventKitRemindersAdapter: NSObject, RemindersSource {
    private let events = EKEventStore()
    private var debounce: Task<Void, Never>?
    var onChange: (@MainActor () -> Void)?

    override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(storeChanged),
                                               name: .EKEventStoreChanged, object: events)
    }

    var authorization: RemindersAuthorization {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess: .authorized
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    func requestAccess() async {
        guard authorization == .notDetermined else { return }
        // Start the request on the main actor; the callback needs only the continuation.
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            events.requestFullAccessToReminders { @Sendable _, _ in
                continuation.resume()
            }
        }
    }

    func fetchReminders() async -> [ReminderItem] {
        guard authorization == .authorized else { return [] }
        let predicate = events.predicateForIncompleteReminders(
            withDueDateStarting: nil, ending: nil, calendars: nil)
        return await withCheckedContinuation { continuation in
            events.fetchReminders(matching: predicate) { @Sendable reminders in
                // Convert on EventKit's callback queue. No EKObject crosses the isolation boundary.
                continuation.resume(returning: (reminders ?? []).compactMap(Self.item))
            }
        }
    }

    nonisolated private static func item(_ reminder: EKReminder) -> ReminderItem? {
        guard !reminder.isCompleted, (1...4).contains(reminder.priority) else { return nil }
        var listColor = ListColor.neutral
        if let cgColor = reminder.calendar.cgColor,
           let rgb = NSColor(cgColor: cgColor)?.usingColorSpace(.sRGB) {
            listColor = ListColor(red: rgb.redComponent, green: rgb.greenComponent, blue: rgb.blueComponent)
        }
        let due = reminder.dueDateComponents.flatMap { components -> Date? in
            var calendar = components.calendar ?? Calendar.autoupdatingCurrent
            calendar.timeZone = components.timeZone ?? .autoupdatingCurrent
            return calendar.date(from: components)
        }
        return ReminderItem(id: reminder.calendarItemIdentifier, title: reminder.title,
                            listColor: listColor, dueDate: due, priority: reminder.priority)
    }

    @objc nonisolated private func storeChanged() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.debounce?.cancel()
            self.debounce = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
                self?.onChange?()
            }
        }
    }
}

#if DEBUG
/// Isolated, read-only inputs for reviewing permission states and a long list on a real Mac.
@MainActor final class PreviewRemindersSource: RemindersSource {
    private let mode: String
    var onChange: (@MainActor () -> Void)?

    init?() {
        guard let mode = ProcessInfo.processInfo.environment["FLOW_PREVIEW_REMINDERS"],
              ["denied", "empty", "long"].contains(mode) else { return nil }
        self.mode = mode
    }

    var authorization: RemindersAuthorization { mode == "denied" ? .denied : .authorized }
    func requestAccess() async {}

    func fetchReminders() async -> [ReminderItem] {
        guard mode == "long" else { return [] }
        let titles = ["整理本周的项目笔记与待确认的设计细节", "完成设计评审", "核对发布清单", "阅读项目提案", "整理访谈记录"]
        let colors = [ListColor(red: 0.30, green: 0.54, blue: 0.86),
                      ListColor(red: 0.55, green: 0.39, blue: 0.74),
                      ListColor(red: 0.24, green: 0.59, blue: 0.43)]
        let today = Calendar.current.startOfDay(for: Date())
        return (0..<50).map { index in
            let due = Calendar.current.date(byAdding: .day, value: index - 1, to: today)
            return ReminderItem(id: "preview-\(index)", title: titles[index % titles.count] + String(format: " · %02d", index + 1),
                                listColor: colors[index % colors.count], dueDate: due, priority: index % 4 + 1)
        }
    }
}
#endif
