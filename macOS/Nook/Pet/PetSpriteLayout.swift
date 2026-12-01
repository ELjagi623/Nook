import Foundation

struct PetSpriteLayout {
    let size: CGSize
    let center: CGPoint
    let anchor: CGPoint

    init(container: CGSize, imageSize: CGSize, footBaseline: Double, poseScale: Double = 1, offsetX: Double = 0, offsetY: Double = 0,
         wallMounted: Bool = false, alphaBounds: CGRect? = nil) {
        let baseline = CGFloat(footBaseline.isFinite ? min(1, max(0.05, footBaseline)) : 1)
        let source = imageSize.width > 0 && imageSize.height > 0 ? imageSize : CGSize(width: 1, height: 1)
        let footLine = max(0, container.height - 24)
        let widthLimit = max(1, container.width - 60)
        let heightLimit = max(1, container.height - 52)
        var scale = min(widthLimit / source.width, heightLimit / source.height)
        scale *= CGFloat(poseScale.isFinite ? min(1.3, max(0.5, poseScale)) : 1)
        let alpha = alphaBounds.flatMap { rect -> CGRect? in
            guard !rect.isNull, rect.width > 0, rect.height > 0,
                  [rect.minX,rect.minY,rect.maxX,rect.maxY].allSatisfy(\.isFinite) else { return nil }
            return rect.intersection(CGRect(x:0,y:0,width:1,height:1))
        } ?? CGRect(x:0,y:0,width:1,height:1)
        let x = container.width / 2 + CGFloat(offsetX.isFinite ? offsetX : 0)
        let line = footLine + CGFloat(offsetY.isFinite ? offsetY : 0)
        // Fit visible pixels around the contact line; transparent canvas cannot shrink the pet.
        for (pixels,room) in [(source.width * max(0,0.5-alpha.minX), x-8),
                              (source.width * max(0,alpha.maxX-0.5), container.width-x-8),
                              (source.height * max(0,baseline-alpha.minY), line-8),
                              (source.height * max(0,alpha.maxY-baseline), container.height-line-8)] where pixels > 0 {
            scale = min(scale,max(0,room)/pixels)
        }
        size = CGSize(width: source.width * scale, height: source.height * scale)
        center = wallMounted ? CGPoint(x: container.width / 2, y: container.height / 2) :
            CGPoint(x: container.width / 2 + CGFloat(offsetX.isFinite ? offsetX : 0), y: footLine - size.height * baseline + size.height / 2 + CGFloat(offsetY.isFinite ? offsetY : 0))
        anchor = CGPoint(x: 0.5, y: wallMounted ? 0.5 : baseline)
    }

    // AppKit-local coordinates, derived from the same layout and transform as PetView.
    func visibleRect(alpha: CGRect, container: CGSize, mirrored: Bool = false,
                     scaleX: CGFloat = 1, scaleY: CGFloat = 1, rotation: Double = 0, offsetY: CGFloat = 0) -> CGRect {
        let rect = CGRect(x: center.x - size.width / 2 + alpha.minX * size.width,
                          y: container.height - center.y + size.height / 2 - alpha.maxY * size.height,
                          width: alpha.width * size.width, height: alpha.height * size.height)
        let pivot = CGPoint(x: center.x + (anchor.x - 0.5) * size.width,
                            y: container.height - center.y - (anchor.y - 0.5) * size.height)
        let radians = CGFloat(-rotation * .pi / 180)
        let points = [(rect.minX,rect.minY),(rect.minX,rect.maxY),(rect.maxX,rect.minY),(rect.maxX,rect.maxY)].map { x,y in
            let dx = (x-pivot.x) * scaleX * (mirrored ? -1 : 1), dy = (y-pivot.y) * scaleY
            return CGPoint(x: pivot.x + dx*cos(radians)-dy*sin(radians),
                           y: pivot.y + dx*sin(radians)+dy*cos(radians)-offsetY)
        }
        let minX = points.map(\.x).min()!, maxX = points.map(\.x).max()!
        let minY = points.map(\.y).min()!, maxY = points.map(\.y).max()!
        return CGRect(x:minX,y:minY,width:maxX-minX,height:maxY-minY)
    }
}
