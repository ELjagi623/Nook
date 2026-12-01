import Foundation

struct PetPositionStore {
    let defaults: UserDefaults

    var isPaused: Bool {
        defaults.bool(forKey: "nook.isPaused")
    }

    func save(origin: CGPoint, isPaused: Bool) {
        guard origin.x.isFinite && origin.y.isFinite else { return }
        defaults.set([Double(origin.x), Double(origin.y)], forKey: "nook.windowOrigin")
        defaults.set(isPaused, forKey: "nook.isPaused")
    }

    func restoredOrigin(visibleFrames: [CGRect], windowSize: CGSize, visibleContent: CGRect? = nil) -> CGPoint? {
        guard let numbers = defaults.array(forKey: "nook.windowOrigin") as? [Double],
              numbers.count == 2, numbers.allSatisfy(\.isFinite) else { return nil }
        let origin = CGPoint(x: numbers[0], y: numbers[1])
        let rect = CGRect(origin: origin, size: windowSize)
        guard let frame = visibleFrames.max(by: { Self.overlap($0, rect) < Self.overlap($1, rect) }),
              Self.overlap(frame, rect) > 0 else { return nil }
        return (visibleContent.map { PetScreenBounds(visibleFrame:frame,windowSize:windowSize,visibleContent:$0) }
            ?? PetScreenBounds(visibleFrame:frame,windowSize:windowSize)).clamped(origin)
    }

    private static func overlap(_ first: CGRect, _ second: CGRect) -> CGFloat {
        let intersection = first.intersection(second)
        return intersection.isNull ? 0 : intersection.width * intersection.height
    }
}
