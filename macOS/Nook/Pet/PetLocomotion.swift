import Foundation

struct PetLocomotionMatch {
    enum Reason: String { case exact, mirrored, adjacent, anyDirection, generic, neutral }
    let pose: PetPose?
    let mirrored: Bool
    let reason: Reason
}

enum PetLocomotionPoseSelector {
    static func select(from poses: [PetPose], defaultPose: PetPose?, type: PetLocomotionType,
                       direction: PetMovementDirection, unitRandom: Double = Double.random(in: 0..<1)) -> PetLocomotionMatch {
        // Only explicitly registered ground-travel poses participate.
        let candidates = poses.filter { $0.primaryCategory == .locomotion && $0.posture != .airborne && $0.locomotionType == type }
        func pick(_ pool: [PetPose], mirrored: Bool, reason: PetLocomotionMatch.Reason) -> PetLocomotionMatch? {
            WeightedSelection.index(weights: pool.map(\.weight), unitRandom: unitRandom).map {
                PetLocomotionMatch(pose: pool[$0], mirrored: mirrored, reason: reason)
            }
        }
        if direction.angle != nil {
            if let match = pick(candidates.filter { $0.matchingDirections.contains(direction) }, mirrored: false, reason: .exact) { return match }
            if let match = pick(candidates.filter {
                $0.allowMirroring && $0.matchingDirections.contains { $0.horizontallyMirrored == direction }
            }, mirrored: true, reason: .mirrored) { return match }
            var nearby: [(PetPose, Bool, CGFloat)] = []
            for pose in candidates {
                for sourceDirection in pose.matchingDirections {
                    for mirror in [false, true] where !mirror || (pose.allowMirroring && sourceDirection.horizontallyMirrored != sourceDirection) {
                        let effective = mirror ? sourceDirection.horizontallyMirrored : sourceDirection
                        guard let angle = effective.angle else { continue }
                        let distance = PetMovementDirection.angularDistance(angle, direction.angle!)
                        let tolerance = pose.directionMatchToleranceDegrees.isFinite ? min(45, max(0, pose.directionMatchToleranceDegrees)) : 0
                        if distance <= CGFloat(tolerance) * .pi / 180 + 0.00001 {
                            nearby.append((pose, mirror, distance))
                        }
                }
                }
            }
            if let nearest = nearby.map({ $0.2 }).min() {
                let pool = nearby.filter { abs($0.2 - nearest) < 0.00001 }
                if let index = WeightedSelection.index(weights: pool.map { $0.0.weight }, unitRandom: unitRandom) {
                    return PetLocomotionMatch(pose: pool[index].0, mirrored: pool[index].1, reason: .adjacent)
                }
            }
        }
        if let match = pick(candidates.filter { $0.matchingDirections.contains(.any) }, mirrored: false, reason: .anyDirection) { return match }
        if let match = pick(candidates.filter { $0.matchingDirections.contains(.none) }, mirrored: false, reason: .generic) { return match }
        let neutral = poses.filter { $0.primaryCategory == .neutral && $0.posture == .standing }
        let fallback = neutral.first ?? poses.first { $0.primaryCategory == .neutral && $0.category == .idle } ?? defaultPose
        let mirrored = fallback.map { $0.allowMirroring && direction.unitVector.dx * CGFloat($0.nativeFacing.rawValue) < -0.001 } ?? false
        return PetLocomotionMatch(pose: fallback, mirrored: mirrored, reason: .neutral)
    }
}

struct PetLocomotion {
    static let safeInset: CGFloat = 0
    static let minimumDistance: CGFloat = 180
    static let maximumDistance: CGFloat = 600
    static let maximumDuration: TimeInterval = 18
    static let walkDuration = 9.0...16.0
    static let recoveryDuration: TimeInterval = 1

    private(set) var targetPoint: CGPoint?
    private(set) var position: CGPoint = .zero
    private(set) var velocity: CGVector = .zero
    private(set) var direction: PetMovementDirection = .none
    private(set) var type: PetLocomotionType = .walk
    private(set) var remaining: TimeInterval = 0
    var isActive: Bool { targetPoint != nil }

    static func speedRange(for type: PetLocomotionType) -> ClosedRange<Double> {
        type == .run ? 55...100 : 24...45
    }

    static func nearbyTarget(from origin: CGPoint, within bounds: PetScreenBounds, maximumDistance: CGFloat = Self.maximumDistance,
                             random: () -> Double = { Double.random(in: 0..<1) }) -> CGPoint? {
        guard origin.x.isFinite, origin.y.isFinite, maximumDistance.isFinite, maximumDistance >= minimumDistance else { return nil }
        for _ in 0..<32 {
            let angle = CGFloat(min(1, max(0, random()))) * .pi * 2
            let distance = minimumDistance + CGFloat(min(1, max(0, random()))) * (maximumDistance - minimumDistance)
            let target = bounds.clamped(CGPoint(x: origin.x + cos(angle) * distance, y: origin.y + sin(angle) * distance))
            let length = hypot(target.x - origin.x, target.y - origin.y)
            if length >= minimumDistance - 0.001 && length <= maximumDistance + 0.001 { return target }
        }
        // A deterministic fallback handles corners and narrow work areas without endless retries.
        for direction in PetMovementDirection.compass {
            if let target = directedTarget(from: origin, direction: direction, distance: maximumDistance, within: bounds),
               hypot(target.x-origin.x,target.y-origin.y) >= minimumDistance { return target }
        }
        return nil
    }

    static func directedTarget(from origin: CGPoint, direction: PetMovementDirection, distance: CGFloat = 96,
                               within bounds: PetScreenBounds) -> CGPoint? {
        guard direction.angle != nil, origin.x.isFinite, origin.y.isFinite, distance.isFinite else { return nil }
        let unit = direction.unitVector
        let range = bounds.originRange
        var available = max(0, distance)
        var entry: CGFloat = 0
        for (value, component, lower, upper) in [(origin.x, unit.dx, range.minX, range.maxX), (origin.y, unit.dy, range.minY, range.maxY)] {
            if abs(component) <= 0.001 {
                // AppKit may round the panel origin by half a point at a visual edge.
                if value < lower-0.500001 || value > upper+0.500001 { return nil }
            } else {
                let a = (lower - value) / component, b = (upper - value) / component
                entry = max(entry, min(a, b))
                available = min(available, max(a, b))
            }
        }
        guard available >= max(1, entry) else { return nil }
        return bounds.clamped(CGPoint(x: origin.x + unit.dx * available, y: origin.y + unit.dy * available))
    }

    @discardableResult
    mutating func start(from origin: CGPoint, target: CGPoint, speed: CGFloat, type: PetLocomotionType,
                        within bounds: PetScreenBounds, durationLimit: TimeInterval = Self.maximumDuration) -> Bool {
        stop(at: origin)
        guard origin.x.isFinite, origin.y.isFinite, target.x.isFinite, target.y.isFinite,
              speed.isFinite && speed > 0, type == .walk || type == .run else { return false }
        let clamped = bounds.clamped(target)
        let dx = clamped.x - origin.x, dy = clamped.y - origin.y
        let length = hypot(dx, dy)
        guard length >= 1 else { return false }
        targetPoint = clamped
        velocity = CGVector(dx: dx / length * speed, dy: dy / length * speed)
        direction = .resolved(velocity: velocity)
        self.type = type
        remaining = durationLimit.isFinite ? min(90,max(0.1,durationLimit)) : Self.maximumDuration
        return true
    }

    mutating func stop(at origin: CGPoint) {
        position = origin
        targetPoint = nil
        velocity = .zero
        direction = .none
        remaining = 0
    }

    // Returns true on arrival, timeout or a changed screen boundary.
    mutating func advance(by elapsed: TimeInterval, within bounds: PetScreenBounds) -> Bool {
        guard let target = targetPoint, elapsed.isFinite && elapsed > 0 else { return false }
        let dt = min(1.0 / 15, elapsed, remaining)
        let distance = hypot(target.x - position.x, target.y - position.y)
        let speed = hypot(velocity.dx, velocity.dy)
        if distance <= speed * dt + 0.5 {
            stop(at: bounds.clamped(target))
            return true
        }
        let proposed = CGPoint(x: position.x + velocity.dx * dt, y: position.y + velocity.dy * dt)
        let next = bounds.clamped(proposed)
        position = next
        remaining -= dt
        direction = .resolved(velocity: velocity, previous: direction)
        if next != proposed || remaining <= 0 {
            stop(at: next)
            return true
        }
        return false
    }
}

enum PetWallSide: String, CaseIterable {
    case left, right
    var title: String { self == .left ? "左侧" : "右侧" }
}

struct PetWallClimb {
    enum Phase: String { case approaching, climbing, holding }
    static let cooldown: TimeInterval = 90
    static let automaticChance = 0.12
    static let speedRange = 18.0...28.0
    static let durationRange = 6.0...12.0
    let side: PetWallSide
    var upward: Bool
    var isCrying = false
    var isPlaced = false
    var phase: Phase = .approaching
    var targetY: CGFloat = 0
    var speed: CGFloat = 0
    var remaining: TimeInterval = 0

    mutating func attach(from origin: CGPoint, within bounds: PetScreenBounds, unit: Double) -> Bool {
        speed = CGFloat(PetBehaviorTiming.sample(Self.speedRange,unit:unit))
        let distance = speed * CGFloat(PetBehaviorTiming.sample(Self.durationRange,unit:unit))
        let range = bounds.originRange
        if upward && range.maxY-origin.y < 30 { upward = false }
        else if !upward && origin.y-range.minY < 30 { upward = true }
        targetY = min(range.maxY,max(range.minY,origin.y + (upward ? distance : -distance)))
        guard abs(targetY-origin.y) >= 1 else { return false }
        remaining = Double(abs(targetY-origin.y)/speed)+0.1
        phase = .climbing
        return true
    }

    mutating func advance(from origin: CGPoint, by dt: TimeInterval, within bounds: PetScreenBounds) -> (CGPoint,Bool) {
        guard dt.isFinite,dt > 0 else { return (origin,false) }
        remaining -= dt
        let x = side == .left ? bounds.originRange.minX : bounds.originRange.maxX
        let target = bounds.clamped(CGPoint(x:x,y:targetY))
        let delta = target.y-origin.y
        let done = abs(delta) <= speed*CGFloat(dt)+0.5 || remaining <= 0
        return (bounds.clamped(CGPoint(x:x,y:done ? target.y : origin.y + (delta > 0 ? 1 : -1)*speed*CGFloat(dt))),done)
    }
}
