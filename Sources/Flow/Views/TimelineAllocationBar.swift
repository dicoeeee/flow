import SwiftUI
import FlowCore

struct TimelineAllocationBar: View {
    let review: TimelineReviewStore
    let entry: TimelineEntry
    let colors: [Color]
    @Binding var previewSeconds: [Int]?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drag: BoundaryDrag?

    private struct BoundaryDrag {
        let index: Int
        let original: [Int]
        let originalEdges: [CGFloat]
        let grabOffset: CGFloat
        var fraction: CGFloat
    }

    private var presets: [SplitPreset] {
        entry.tasks.count == 2 ? [.even, .sevenThree, .eightTwo] : [.even, .fiveThreeTwo]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            GeometryReader { geometry in
                let width = max(1, geometry.size.width)
                let boundaries = paintedEdges
                ZStack(alignment: .leading) {
                    HStack(spacing: 0) {
                        ForEach(entry.tasks.indices, id: \.self) { i in
                            colors[i].frame(width: width * max(0, boundaries[i + 1] - boundaries[i]))
                        }
                    }.frame(height: 8).clipShape(Capsule())
                    ForEach(0..<(entry.tasks.count - 1), id: \.self) { i in
                        Circle().fill(.white)
                            .overlay(Circle().strokeBorder(.black.opacity(0.55), lineWidth: 1.25))
                            .frame(width: 13, height: 13)
                            .offset(x: width * boundaries[i + 1] - 6.5)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(entry.tasks[i].title)与\(entry.tasks[i + 1].title)的时间分界")
                            .accessibilityValue(review.duration((previewSeconds ?? entry.allocatedSeconds)[i], precise: true))
                            .accessibilityAdjustableAction { adjust(i, direction: $0) }
                    }
                }
                .frame(width: width, height: 25, alignment: .leading)
                .overlay {
                    AllocationPointerInput(moved: { start, x in track(start: start, x: x, width: width) },
                        released: { start, x in finish(start: start, x: x, width: width) }, cancelled: clearDrag)
                        .accessibilityHidden(true)
                }
            }
            .frame(height: 25)
            HStack(spacing: 6) {
                Spacer(minLength: 0)
                ForEach(presets, id: \.rawValue) { preset in
                    Button {
                        withAnimation(FlowMotion.morph(reduceMotion: reduceMotion)) {
                            review.updateEntryWeights(id: entry.id, weights: preset.weights)
                        }
                    } label: {
                        Text(preset.rawValue).font(.caption2).padding(.horizontal, 5).padding(.vertical, 3)
                            .background(.primary.opacity(entry.weights == preset.weights ? 0.13 : 0.04), in: Capsule())
                    }
                }
            }
        }
        .onDisappear { clearDrag() }
    }

    private func edges(for shares: [Int]) -> [CGFloat] {
        let total = CGFloat(max(1, entry.activeSeconds))
        var sum = 0
        let ends = shares.map { sum += $0; return CGFloat(sum) / total }
        return [0] + ends.dropLast() + [1]
    }

    private var paintedEdges: [CGFloat] {
        guard let drag else { return edges(for: entry.allocatedSeconds) }
        var positions = drag.originalEdges
        positions[drag.index + 1] = drag.fraction
        return positions
    }

    /// The track owns one stationary hit area. Pin the nearest divider for the entire gesture,
    /// including reversals and movement outside the track or across the other handle.
    private func reading(start: CGFloat, x: CGFloat, width: CGFloat) -> BoundaryDrag {
        var current: BoundaryDrag
        if let drag {
            current = drag
        } else {
            let shares = entry.allocatedSeconds
            let positions = edges(for: shares)
            let candidates = 0..<(shares.count - 1)
            let index = candidates.min { lhs, rhs in
                let left = abs(width * positions[lhs + 1] - start)
                let right = abs(width * positions[rhs + 1] - start)
                return left == right ? (x < start ? lhs < rhs : lhs > rhs) : left < right
            }!
            let offset = start - width * positions[index + 1]
            current = BoundaryDrag(index: index, original: shares, originalEdges: positions,
                                   grabOffset: abs(offset) <= 12 ? offset : 0, fraction: positions[index + 1])
        }
        let fraction = (x - current.grabOffset) / width
        current.fraction = min(current.originalEdges[current.index + 2], max(current.originalEdges[current.index], fraction))
        return current
    }

    private func track(start: CGFloat, x: CGFloat, width: CGFloat) {
        guard drag != nil || abs(x - start) >= 1 else { return }
        let current = reading(start: start, x: x, width: width)
        let shares = review.movingBoundary(current.index, to: current.fraction, in: current.original)
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            drag = current
            if previewSeconds != shares { previewSeconds = shares }
        }
    }

    private func finish(start: CGFloat, x: CGFloat, width: CGFloat) {
        guard abs(x - start) >= 1 else { clearDrag(); return }
        let current = reading(start: start, x: x, width: width)
        let result = review.movingBoundary(current.index, to: current.fraction, in: current.original)
        clearDrag()
        if result != current.original { review.updateEntryWeights(id: entry.id, weights: result.map(Double.init)) }
    }

    private func clearDrag() {
        drag = nil
        previewSeconds = nil
    }

    private func adjust(_ index: Int, direction: AccessibilityAdjustmentDirection) {
        let shares = entry.allocatedSeconds
        let fraction = edges(for: shares)[index + 1]
        let step = Double(entry.activeSeconds >= 900 ? 300 : 60) / Double(max(1, entry.activeSeconds))
        let result = review.movingBoundary(index, to: fraction + (direction == .increment ? step : -step), in: shares)
        if result != shares { review.updateEntryWeights(id: entry.id, weights: result.map(Double.init)) }
    }
}
