import SwiftUI
import FlowCore

/// Review colors identify work items. EventKit list colors still identify lists in the reminder picker.
struct TimelinePalette {
    private static let tones: [Color] = [
        FlowTheme.color(light: 0x3869AC, dark: 0x81B3FF),
        FlowTheme.color(light: 0xAE610C, dark: 0xFFC06B),
        FlowTheme.color(light: 0x14816C, dark: 0x65D6B2),
        FlowTheme.color(light: 0x8756AD, dark: 0xC9A2F1),
        FlowTheme.color(light: 0xB44569, dark: 0xFF96A8),
        FlowTheme.color(light: 0x257C93, dark: 0x72D2E7)
    ]
    private let slots: [String: Int]

    init(items: [TimelineItem]) {
        var neighbours: [String: Set<String>] = [:]
        for case let .entry(entry) in items {
            let keys = entry.tasks.isEmpty ? ["自由专注"] : entry.tasks.map(\.bucketID)
            for key in keys { neighbours[key, default: []].formUnion(keys) }
        }

        // Sorting by identity keeps the same colors when a drag reorders the daily ranking.
        var byKey: [String: Int] = [:]
        var counts = Array(repeating: 0, count: Self.tones.count)
        for key in neighbours.keys.sorted() {
            let taken = Set(neighbours[key, default: []].compactMap { byKey[$0] })
            let available = counts.indices.filter { !taken.contains($0) }
            let slot = available.min { (counts[$0], $0) < (counts[$1], $1) } ?? counts.count
            if slot == counts.count { counts.append(0) }
            byKey[key] = slot
            counts[slot] += 1
        }
        slots = byKey
    }

    func color(for bucket: TaskTimeBucket) -> Color {
        Self.color(at: slots[bucket.id] ?? 0)
    }

    func colors(for tasks: [TimelineTask]) -> [Color] {
        let preferred = tasks.map { slots[$0.bucketID] }
        let reserved = Set(preferred.compactMap { $0 })
        var used = Set<Int>()
        return preferred.map { slot in
            if let slot, used.insert(slot).inserted { return Self.color(at: slot) }
            // Draft labels and distinct reminders with the same title still need independent segments.
            let free = Self.tones.indices.first { !reserved.contains($0) && !used.contains($0) } ?? 0
            used.insert(free)
            return Self.color(at: free)
        }
    }

    private static func color(at slot: Int) -> Color {
        if tones.indices.contains(slot) { return tones[slot] }
        let hue = (Double(slot) * 0.618_033_989).truncatingRemainder(dividingBy: 1)
        return Color(hue: hue, saturation: 0.58, brightness: 0.78)
    }
}
