import Foundation

public struct ListColor: Equatable, Codable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public static let neutral = Self(red: 0.50, green: 0.53, blue: 0.58)
}

public struct ReminderItem: Identifiable, Equatable, Sendable {
    public let id: String
    public var title: String
    public var listColor: ListColor
    public var dueDate: Date?
    public var priority: Int
    public var isCompleted: Bool

    public init(id: String, title: String, listColor: ListColor = .neutral, dueDate: Date? = nil,
                priority: Int, isCompleted: Bool = false) {
        self.id = id
        self.title = title
        self.listColor = listColor
        self.dueDate = dueDate
        self.priority = priority
        self.isCompleted = isCompleted
    }

    public var snapshot: TimelineTask { TimelineTask(id: id, title: title, listColor: listColor, reminderID: id) }

    public func dueHint(on date: Date, calendar: Calendar = .autoupdatingCurrent) -> String? {
        guard let dueDate else { return nil }
        if calendar.isDate(dueDate, inSameDayAs: date) { return "今天" }
        return dueDate < date ? "已逾期" : nil
    }
}

public enum RemindersAuthorization: Equatable, Sendable {
    case notDetermined, denied, authorized
}

@MainActor public protocol RemindersSource: AnyObject {
    var authorization: RemindersAuthorization { get }
    var onChange: (@MainActor () -> Void)? { get set }
    func requestAccess() async
    func fetchReminders() async -> [ReminderItem]
}

public func filterAndSortHighPriority(_ items: [ReminderItem]) -> [ReminderItem] {
    items.filter { !$0.isCompleted && (1...4).contains($0.priority) }.sorted { lhs, rhs in
        switch (lhs.dueDate, rhs.dueDate) {
        case (let l?, let r?) where l != r: return l < r
        case (_?, nil): return true
        case (nil, _?): return false
        default:
            let order = lhs.title.localizedStandardCompare(rhs.title)
            return order == .orderedSame ? lhs.id < rhs.id : order == .orderedAscending
        }
    }
}
