import Foundation

struct PetScreenBounds {
    let originRange: CGRect
    private init(originRange: CGRect) { self.originRange = originRange }

    init(visibleFrame: CGRect, windowSize: CGSize, visibleContent: CGRect, margin: CGFloat = 4) {
        guard !visibleContent.isNull, visibleContent.width > 0, visibleContent.height > 0,
              [visibleContent.minX,visibleContent.minY,visibleContent.maxX,visibleContent.maxY].allSatisfy(\.isFinite) else {
            self.init(visibleFrame: visibleFrame,windowSize: windowSize); return
        }
        let gap = margin.isFinite ? max(0,margin) : 4
        // Only transparent window margins may leave the work area. Keep a draggable panel overlap.
        let overlapX = min(72,windowSize.width), overlapY = min(72,windowSize.height)
        let minX = max(visibleFrame.minX-visibleContent.minX+gap, visibleFrame.minX-windowSize.width+overlapX)
        let minY = max(visibleFrame.minY-visibleContent.minY+gap, visibleFrame.minY-windowSize.height+overlapY)
        let maxX = min(visibleFrame.maxX-visibleContent.maxX-gap, visibleFrame.maxX-overlapX)
        let maxY = min(visibleFrame.maxY-visibleContent.maxY-gap, visibleFrame.maxY-overlapY)
        self.init(originRange:CGRect(x:minX,y:minY,width:max(0,maxX-minX),height:max(0,maxY-minY)))
    }

    init(visibleFrame: CGRect, windowSize: CGSize, safeInset: CGFloat = 0) {
        let inset = safeInset.isFinite ? max(0, safeInset) : 0
        let insetX = min(inset, max(0, visibleFrame.width - windowSize.width) / 2)
        let insetY = min(inset, max(0, visibleFrame.height - windowSize.height) / 2)
        originRange = CGRect(
            x: visibleFrame.minX + insetX,
            y: visibleFrame.minY + insetY,
            width: max(0, visibleFrame.width - windowSize.width - insetX * 2),
            height: max(0, visibleFrame.height - windowSize.height - insetY * 2)
        )
    }

    func fixingFloor(at y: CGFloat) -> PetScreenBounds {
        guard y.isFinite else { return self }
        return PetScreenBounds(originRange:CGRect(x:originRange.minX,y:y,width:originRange.width,
            height:max(0,originRange.maxY-y)))
    }

    func clamped(_ origin: CGPoint) -> CGPoint {
        CGPoint(
            x: origin.x.isFinite ? min(originRange.maxX, max(originRange.minX, origin.x)) : originRange.minX,
            y: origin.y.isFinite ? min(originRange.maxY, max(originRange.minY, origin.y)) : originRange.minY
        )
    }
}

struct PetEdgePlacementPolicy {
    static let enterGap: CGFloat = 18
    static let leaveGap: CGFloat = 32
    static let bottomCornerGap: CGFloat = enterGap
    static let hangDuration = 18.0...30.0

    static func side(for outline: CGRect, in frame: CGRect, retaining side: PetWallSide? = nil) -> PetWallSide? {
        guard !outline.isNull, outline.width > 0, outline.height > 0,
              outline.intersects(frame) else { return nil }
        let left = outline.minX-frame.minX, right = frame.maxX-outline.maxX
        if let side, (side == .left ? left : right) <= leaveGap { return side }
        if min(left,right) <= enterGap { return left <= right ? .left : .right }
        return nil
    }

    static func bottomCornerSide(for outline: CGRect, in frame: CGRect,
                                 retaining side: PetWallSide? = nil) -> PetWallSide? {
        guard outline.minY-frame.minY <= bottomCornerGap else { return nil }
        return self.side(for: outline, in: frame, retaining: side)
    }
}
