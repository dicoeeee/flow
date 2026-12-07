import Foundation
import CoreGraphics

public enum CapsuleAlignment: Sendable { case leading, trailing }

public struct DisplayArea: Equatable, Sendable {
    public let id: UInt32
    public let visibleFrame: CGRect

    public init(id: UInt32, visibleFrame: CGRect) {
        self.id = id
        self.visibleFrame = visibleFrame
    }
}

/// Fractions of the available travel survive resolution changes. The old global
/// center identifies the nearest remaining display after a monitor is unplugged.
public struct CapsuleAnchor: Codable, Equatable, Sendable {
    public let displayID: UInt32
    let xFraction: CGFloat
    let yFraction: CGFloat
    let globalCenter: CGPoint
    let sideDocked: Bool?
}

public enum CapsulePlacement {
    public static let horizontalMargin: CGFloat = 6
    public static let verticalMargin: CGFloat = 8

    public static func window(around body: CGRect) -> CGRect {
        body.insetBy(dx: -horizontalMargin, dy: -verticalMargin)
    }

    public static func paintedBody(in window: CGRect) -> CGRect {
        window.insetBy(dx: horizontalMargin, dy: verticalMargin)
    }

    public static func roundedSize(_ size: CGSize) -> CGSize {
        CGSize(width: ceil(size.width), height: ceil(size.height))
    }

    public static func nearestDisplay(to frame: CGRect, in displays: [DisplayArea]) -> DisplayArea? {
        nearestDisplay(to: CGPoint(x: frame.midX, y: frame.midY), in: displays)
    }

    public static func translated(_ frame: CGRect, by delta: CGPoint) -> CGRect {
        frame.offsetBy(dx: delta.x, dy: delta.y)
    }

    public static func interpolated(_ frame: CGRect, toward point: CGPoint, fraction: CGFloat) -> CGRect {
        frame.offsetBy(dx: (point.x - frame.minX) * fraction, dy: (point.y - frame.minY) * fraction)
    }

    private static let snapDistance: CGFloat = 18
    private static let edgeInset: CGFloat = 14

    public static func isAtSide(_ frame: CGRect, in area: CGRect) -> Bool {
        min(frame.minX - area.minX, area.maxX - frame.maxX) <= snapDistance
    }

    public static func defaultOrigin(capsuleSize size: CGSize, visibleFrame area: CGRect) -> CGPoint {
        clampedOrigin(CGPoint(x: area.maxX - size.width - 16, y: area.maxY - size.height - 16),
                      size: size, in: area)
    }

    public static func clampedOrigin(_ origin: CGPoint, size: CGSize, in area: CGRect) -> CGPoint {
        CGPoint(x: clamp(origin.x, lower: area.minX, upper: area.maxX - size.width),
                y: clamp(origin.y, lower: area.minY, upper: area.maxY - size.height))
    }

    public static func clampedAndSnappedOrigin(currentOrigin: CGPoint, capsuleSize: CGSize,
                                               visibleFrame: CGRect) -> CGPoint {
        let origin = clampedOrigin(currentOrigin, size: capsuleSize, in: visibleFrame)
        func snap(_ value: CGFloat, _ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
            let lowGap = value - lower
            let highGap = upper - value
            guard min(lowGap, highGap) <= snapDistance else { return value }
            return clamp(lowGap <= highGap ? lower + edgeInset : upper - edgeInset, lower: lower, upper: upper)
        }
        return CGPoint(x: snap(origin.x, visibleFrame.minX, visibleFrame.maxX - capsuleSize.width),
                       y: snap(origin.y, visibleFrame.minY, visibleFrame.maxY - capsuleSize.height))
    }

    public static func expansionAlignment(capsuleCenterX: CGFloat, visibleFrame: CGRect) -> CapsuleAlignment {
        capsuleCenterX >= visibleFrame.midX ? .trailing : .leading
    }

    public static func resizedFrame(_ old: CGRect, to size: CGSize, alignment: CapsuleAlignment,
                                    in area: CGRect) -> CGRect {
        let fitted = CGSize(width: min(size.width, area.width), height: min(size.height, area.height))
        let aligned = alignedFrame(old, to: fitted, alignment: alignment)
        return CGRect(origin: clampedOrigin(aligned.origin, size: fitted, in: area), size: fitted)
    }

    /// While held, the pointer can cross a gap or the edge of a display.
    public static func alignedFrame(_ old: CGRect, to size: CGSize, alignment: CapsuleAlignment) -> CGRect {
        CGRect(x: alignment == .trailing ? old.maxX - size.width : old.minX,
               y: old.midY - size.height / 2, width: size.width, height: size.height)
    }

    public static func nearestDisplay(to point: CGPoint, in displays: [DisplayArea]) -> DisplayArea? {
        func distance(_ area: DisplayArea) -> CGFloat {
            let rect = area.visibleFrame
            let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
            let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
            return dx * dx + dy * dy
        }
        return displays.min { distance($0) < distance($1) }
    }

    public static func anchor(for frame: CGRect, in display: DisplayArea) -> CapsuleAnchor {
        let area = display.visibleFrame
        let origin = clampedOrigin(frame.origin, size: frame.size, in: area)
        return CapsuleAnchor(displayID: display.id,
                             xFraction: (origin.x - area.minX) / max(1, area.width - frame.width),
                             yFraction: (origin.y - area.minY) / max(1, area.height - frame.height),
                             globalCenter: CGPoint(x: frame.midX, y: frame.midY),
                             sideDocked: isAtSide(frame, in: area))
    }

    public static func restoredFrame(anchor: CapsuleAnchor?, size: CGSize, displays: [DisplayArea]) -> CGRect? {
        restoredPlacement(anchor: anchor, size: size, displays: displays)?.frame
    }

    public static func restoredPlacement(anchor: CapsuleAnchor?, size: CGSize, displays: [DisplayArea])
        -> (frame: CGRect, display: DisplayArea, sideDocked: Bool)? {
        guard let primary = displays.first else { return nil }
        guard let anchor else {
            return (CGRect(origin: defaultOrigin(capsuleSize: size, visibleFrame: primary.visibleFrame), size: size), primary, false)
        }
        let display = displays.first { $0.id == anchor.displayID }
            ?? nearestDisplay(to: anchor.globalCenter, in: displays) ?? primary
        let area = display.visibleFrame
        var origin = CGPoint(x: area.minX + anchor.xFraction * (area.width - size.width),
                             y: area.minY + anchor.yFraction * (area.height - size.height))
        let docked = anchor.sideDocked ?? (anchor.displayID == display.id && isAtSide(CGRect(origin: origin, size: size), in: area))
        if docked {
            origin.x = anchor.xFraction < 0.5 ? area.minX + edgeInset : area.maxX - edgeInset - size.width
        }
        return (CGRect(origin: clampedOrigin(origin, size: size, in: area), size: size), display, docked)
    }

    private static func clamp(_ value: CGFloat, lower: CGFloat, upper: CGFloat) -> CGFloat {
        max(lower, min(upper, value))
    }
}
