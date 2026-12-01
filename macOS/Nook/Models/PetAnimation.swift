import Foundation

enum PetAnimationKind: String, Codable {
    case idle
    case walk
    case interaction
}

enum PetActivity {
    case idle
    case walk
    case interaction
    case drag
    case `throw`
    case landing
}

enum PetFacing: Double {
    case left = -1
    case right = 1

    mutating func turn() {
        self = self == .left ? .right : .left
    }
}

struct PetAnimationFrame: Codable {
    let resourceName: String
    // Normalized distance from the image's top to the feet.
    var footBaseline: Double? = nil
}

struct PetAnimation: Codable {
    let name: String
    let kind: PetAnimationKind
    var frames: [PetAnimationFrame] = []
    var frameInterval: TimeInterval = 1.0 / 12
    var loop = true
    var weight: Double = 1
    var allowMirroring = true

    var framesPerSecond: Double {
        1 / safeFrameInterval
    }

    var safeFrameInterval: TimeInterval {
        frameInterval.isFinite && frameInterval > 0 ? max(1.0 / 120, frameInterval) : 1.0 / 12
    }

    func frameIndex(at elapsed: TimeInterval, frameCount: Int) -> Int? {
        guard frameCount > 0 else { return nil }
        let time = elapsed.isFinite ? max(0, elapsed) : 0
        if loop {
            let duration = safeFrameInterval * Double(frameCount)
            return min(frameCount - 1, Int(time.truncatingRemainder(dividingBy: duration) / safeFrameInterval))
        }
        return Int(min(Double(frameCount - 1), floor(time / safeFrameInterval)))
    }
}

enum WeightedSelection {
    static func index(weights: [Double], unitRandom: Double) -> Int? {
        let valid = weights.map { $0.isFinite && $0 > 0 ? $0 : 0 }
        let total = valid.reduce(0, +)
        guard total.isFinite && total > 0 else { return nil }
        let unit = unitRandom.isFinite ? min(max(0, unitRandom), 1.nextDown) : 0
        let target = unit * total
        var cumulative: Double = 0
        for (index, weight) in valid.enumerated() {
            cumulative += weight
            if weight > 0 && target < cumulative { return index }
        }
        return valid.lastIndex(where: { $0 > 0 })
    }
}
