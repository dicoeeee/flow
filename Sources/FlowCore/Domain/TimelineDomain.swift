import Foundation

public struct TimelineTask: Identifiable, Equatable, Codable, Sendable {
    public let id: String
    public var title: String
    public let listColor: ListColor?
    public let reminderID: String?
    public var bucketID: String {
        title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .folding(options: [.caseInsensitive, .widthInsensitive], locale: Locale(identifier: "zh_CN"))
    }

    public init(id: String = UUID().uuidString, title: String, listColor: ListColor? = nil, reminderID: String? = nil) {
        self.id = id
        self.title = title
        self.listColor = listColor
        self.reminderID = reminderID
    }
}

public enum TimelineEntryKind: String, Codable, Sendable {
    case completedFocus, partialFocus, manualActivity
    public var label: String {
        switch self {
        case .completedFocus: "达标专注"
        case .partialFocus: "片段"
        case .manualActivity: "补充"
        }
    }
}

public struct TimelineEntry: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public let dayKey: String
    public let kind: TimelineEntryKind
    public internal(set) var startedAt: Date
    public internal(set) var endedAt: Date
    public internal(set) var activeSeconds: Int
    public let plannedSeconds: Int
    public internal(set) var overtimeSeconds: Int
    public internal(set) var tasks: [TimelineTask]
    public internal(set) var weights: [Double]?

    public var titles: String { tasks.isEmpty ? "自由专注" : tasks.map(\.title).joined(separator: " · ") }
    public var allocatedSeconds: [Int] { TimelineDomain.allocateSeconds(total: activeSeconds, count: tasks.count, weights: weights) }
}

public struct TimelineGap: Equatable, Sendable {
    public let startedAt: Date
    public let endedAt: Date
    public var seconds: Int { Int(endedAt.timeIntervalSince(startedAt)) }
}

public enum TimelineItem: Identifiable, Equatable, Sendable {
    case entry(TimelineEntry), gap(TimelineGap)
    public var id: String {
        switch self {
        case .entry(let entry): entry.id.uuidString
        case .gap(let gap): "gap-\(gap.startedAt.timeIntervalSinceReferenceDate)-\(gap.endedAt.timeIntervalSinceReferenceDate)"
        }
    }
}

public enum SplitPreset: String, CaseIterable, Sendable {
    case even = "均分", sevenThree = "7:3", eightTwo = "8:2", fiveThreeTwo = "5:3:2"
    public var weights: [Double]? {
        switch self {
        case .even: nil
        case .sevenThree: [7, 3]
        case .eightTwo: [8, 2]
        case .fiveThreeTwo: [5, 3, 2]
        }
    }
}

public enum TimelineDomain {
    public static func cleanTasks(_ input: [TimelineTask]) -> [TimelineTask] {
        var seen = Set<String>()
        return Array(input.compactMap { task -> TimelineTask? in
            var task = task
            task.title = task.title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard !task.title.isEmpty, seen.insert(task.id).inserted else { return nil }
            return task
        }.prefix(3))
    }

    /// Hamilton apportionment, with stable task order breaking equal fractional remainders.
    public static func allocateSeconds(total: Int, count: Int, weights: [Double]?) -> [Int] {
        guard count > 0 else { return [] }
        let total = max(0, total)
        guard let weights, weights.count == count, weights.allSatisfy({ $0.isFinite && $0 > 0 }),
              let largest = weights.max() else {
            return (0..<count).map { total / count + ($0 < total % count ? 1 : 0) }
        }
        let scaled = weights.map { $0 / largest }
        let sum = scaled.reduce(0, +)
        let quotas = scaled.map { $0 / sum * Double(total) }
        var remaining = total
        var shares = quotas.map { quota in
            let floor = quota >= Double(remaining) ? remaining : Int(quota)
            remaining -= floor
            return floor
        }
        let fractions = quotas.map { $0 - $0.rounded(.down) }
        let order = shares.indices.sorted { fractions[$0] == fractions[$1] ? $0 < $1 : fractions[$0] > fractions[$1] }
        for (rank, i) in order.enumerated() {
            shares[i] += remaining / count + (rank < remaining % count ? 1 : 0)
        }
        return shares
    }

    /// Only the two neighbours exchange time. All other boundaries stay at their original positions.
    public static func movingBoundary(_ index: Int, to fraction: Double, in shares: [Int]) -> [Int] {
        guard shares.indices.contains(index), shares.indices.contains(index + 1), fraction.isFinite else { return shares }
        let total = shares.reduce(0, +)
        let pair = shares[index] + shares[index + 1]
        let minimum = total >= shares.count * 60 ? 60 : 1
        guard pair >= 2 * minimum else { return shares }
        let beforePair = shares.prefix(index).reduce(0, +)
        let step = total >= 900 ? 300 : 60
        let target = Double(total) * min(1, max(0, fraction)) - Double(beforePair)
        let left = min(pair - minimum, max(minimum, Int((target / Double(step)).rounded()) * step))
        var result = shares
        result[index] = left
        result[index + 1] = pair - left
        return result
    }

    public static func buildTimelineItems(entries: [TimelineEntry], minGapSeconds: Int = 900) -> [TimelineItem] {
        let ordered = entries.sorted { ($0.startedAt, $0.id.uuidString) < ($1.startedAt, $1.id.uuidString) }
        var items: [TimelineItem] = []
        var coveredUntil: Date?
        for entry in ordered {
            if let end = coveredUntil, entry.startedAt.timeIntervalSince(end) >= Double(minGapSeconds), entry.startedAt > end {
                items.append(.gap(TimelineGap(startedAt: end, endedAt: entry.startedAt)))
            }
            items.append(.entry(entry))
            coveredUntil = max(coveredUntil ?? entry.endedAt, entry.endedAt)
        }
        return items
    }
}
