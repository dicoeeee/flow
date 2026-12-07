import Foundation
import Testing
@testable import FlowCore

struct CapsulePlacementTests {
    let area = CGRect(x: -1000, y: 40, width: 1000, height: 700)
    let size = CGSize(width: 120, height: 40)

    @Test func firstLaunchUsesPrimaryVisibleFrameAndSixteenPointInsets() {
        let origin = CapsulePlacement.defaultOrigin(capsuleSize: size, visibleFrame: area)
        #expect(origin == CGPoint(x: -136, y: 684))
        let screen = DisplayArea(id: 1, visibleFrame: area)
        #expect(CapsulePlacement.restoredFrame(anchor: nil, size: size, displays: [screen])?.origin == origin)
        #expect(CapsulePlacement.restoredFrame(anchor: nil, size: size, displays: []) == nil)
    }

    @Test func allEdgesIncludeEighteenAndSnapToFourteen() {
        func snap(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CapsulePlacement.clampedAndSnappedOrigin(currentOrigin: CGPoint(x: x, y: y),
                                                     capsuleSize: size, visibleFrame: area)
        }
        #expect(snap(-982, 58) == CGPoint(x: -986, y: 54))
        #expect(snap(-138, 682) == CGPoint(x: -134, y: 686))
        #expect(snap(-981.5, 58.5) == CGPoint(x: -981.5, y: 58.5))
        #expect(snap(-138.5, 681.5) == CGPoint(x: -138.5, y: 681.5))
        #expect(snap(-1600, 2200) == CGPoint(x: -986, y: 686))
        #expect(snap(1600, -2200) == CGPoint(x: -134, y: 54))
    }

    @Test func inwardExpansionKeepsTimeEdgeSteadyAndFits() {
        #expect(CapsulePlacement.expansionAlignment(capsuleCenterX: -700, visibleFrame: area) == .leading)
        #expect(CapsulePlacement.expansionAlignment(capsuleCenterX: -500, visibleFrame: area) == .trailing)
        let old = CGRect(x: -150, y: 170, width: 120, height: 40)
        let wide = CGSize(width: 350, height: 40)
        #expect(CapsulePlacement.resizedFrame(old, to: wide, alignment: .trailing, in: area).maxX == old.maxX)
        #expect(CapsulePlacement.resizedFrame(old, to: wide, alignment: .leading, in: area).maxX == area.maxX)
        #expect(CapsulePlacement.resizedFrame(area, to: CGSize(width: 3000, height: 3000), alignment: .leading, in: area) == area)
    }

    @Test func heldResizePreservesPointerEdgeBetweenDisplaysWithoutClamping() {
        let held = CGRect(x: -1250, y: -75, width: 233, height: 38)
        let silent = CGSize(width: 93, height: 38)
        let trailing = CapsulePlacement.alignedFrame(held, to: silent, alignment: .trailing)
        let leading = CapsulePlacement.alignedFrame(held, to: silent, alignment: .leading)
        #expect(trailing.maxX == held.maxX && trailing.midY == held.midY)
        #expect(leading.minX == held.minX && leading.midY == held.midY)
        #expect(trailing.size == silent && leading.size == silent)
    }

    @Test func onlySideDropsParkAndKeepTheSameInsetWhenTheTitleFolds() throws {
        let display = DisplayArea(id: 1, visibleFrame: area)
        let narrow = CGSize(width: 93, height: 38)
        let wide = CGSize(width: 368, height: 38)
        for right in [false, true] {
            let edgeX = right ? area.maxX - size.width : area.minX
            let atThreshold = CGRect(origin: CGPoint(x: edgeX + (right ? -18 : 18), y: area.midY), size: size)
            #expect(CapsulePlacement.isAtSide(atThreshold, in: area))
            #expect(!CapsulePlacement.isAtSide(atThreshold.offsetBy(dx: right ? -0.5 : 0.5, dy: 0), in: area))
            let snapped = CapsulePlacement.clampedAndSnappedOrigin(currentOrigin: atThreshold.origin,
                                                                    capsuleSize: size, visibleFrame: area)
            let anchor = CapsulePlacement.anchor(for: CGRect(origin: snapped, size: size), in: display)
            let changed = DisplayArea(id: 2, visibleFrame: area.offsetBy(dx: 1200, dy: -600))
            for screen in [display, changed] {
                for surfaceSize in [narrow, wide] {
                    let restored = try #require(CapsulePlacement.restoredPlacement(anchor: anchor, size: surfaceSize, displays: [screen]))
                    #expect(restored.sideDocked)
                    #expect(right ? restored.frame.maxX == screen.visibleFrame.maxX - 14
                                  : restored.frame.minX == screen.visibleFrame.minX + 14)
                }
            }
        }
        for y in [area.minY + 14, area.maxY - size.height - 14] {
            let anchor = CapsulePlacement.anchor(for: CGRect(origin: CGPoint(x: area.midX, y: y), size: size), in: display)
            #expect(CapsulePlacement.restoredPlacement(anchor: anchor, size: narrow, displays: [display])?.sideDocked == false)
        }
        #expect(CapsulePlacement.restoredPlacement(anchor: nil, size: size, displays: [display])?.sideDocked == false)
    }

    @Test func savedPositionsFromBeforeSideDockingRestoreAtTheCorrectEdge() throws {
        let display = DisplayArea(id: 3, visibleFrame: CGRect(x: 0, y: 0, width: 2560, height: 1410))
        let json = #"{"displayID":3,"xFraction":0.994,"yFraction":0.5,"globalCenter":[2430,705]}"#
        let anchor = try JSONDecoder().decode(CapsuleAnchor.self, from: Data(json.utf8))
        let restored = try #require(CapsulePlacement.restoredPlacement(anchor: anchor, size: size, displays: [display]))
        #expect(restored.sideDocked)
        #expect(restored.frame.maxX == display.visibleFrame.maxX - 14)
    }

    @Test func relativeAnchorSurvivesResolutionChangeAndDisconnectedDisplays() throws {
        let primary = DisplayArea(id: 1, visibleFrame: area)
        let old = DisplayArea(id: 2, visibleFrame: area.offsetBy(dx: 1000, dy: 0))
        let far = DisplayArea(id: 3, visibleFrame: area.offsetBy(dx: 5000, dy: 0))
        let frame = CGRect(x: 440, y: 370, width: 120, height: 40)
        let anchor = CapsulePlacement.anchor(for: frame, in: old)
        #expect(CapsulePlacement.restoredFrame(anchor: anchor, size: size, displays: [primary, old]) == frame)
        let restored = try #require(CapsulePlacement.restoredFrame(anchor: anchor, size: size, displays: [far, primary]))
        #expect(primary.visibleFrame.contains(restored))
        let smaller = DisplayArea(id: old.id, visibleFrame: CGRect(x: 5, y: -20, width: 600, height: 400))
        let resized = try #require(CapsulePlacement.restoredFrame(anchor: anchor, size: size, displays: [primary, smaller]))
        #expect(resized.midX == smaller.visibleFrame.midX && resized.midY == smaller.visibleFrame.midY)
        #expect(CapsulePlacement.nearestDisplay(to: frame.origin, in: []) == nil)
    }
}
