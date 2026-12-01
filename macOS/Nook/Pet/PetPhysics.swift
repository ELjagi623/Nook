import CoreGraphics
import Foundation

enum PetThrowLandingStrength: String { case light, heavy }

struct PetThrowLandingPolicy {
    // The middle band needs a meaningful actual descent as supporting evidence.
    var heavyImpactSpeed: CGFloat = 750
    var supportedImpactSpeed: CGFloat = 650
    var supportingDropHeight: CGFloat = 160

    func classify(_ impact: PetPhysics.LandingImpact) -> PetThrowLandingStrength {
        impact.verticalSpeed >= heavyImpactSpeed ||
            (impact.verticalSpeed >= supportedImpactSpeed && impact.dropHeight >= supportingDropHeight) ? .heavy : .light
    }
}

struct PetPhysics {
    struct LandingImpact {
        let verticalSpeed: CGFloat
        let horizontalSpeed: CGFloat
        let dropHeight: CGFloat
    }
    enum MotionPhase: String { case airborne, rebound, groundSlide, settled }
    struct StepResult {
        var firstGroundImpact: LandingImpact?
        var didLand = false
        var didBounce = false
        var landingSpeed: CGFloat = 0
        var wallImpactSpeed: CGFloat = 0
        var wallSide: PetWallSide?
        var wallContactPosition: CGPoint?
        var ceilingContactPosition: CGPoint?
        var phase: MotionPhase = .airborne
    }

    static let throwThreshold: CGFloat = 240
    static let maximumSpeed: CGFloat = 1400
    static let gravity: CGFloat = 1100
    static let airDamping: CGFloat = 0.35
    static let groundFriction: CGFloat = 4.5
    static let wallRestitution: CGFloat = 0.55
    static let ceilingRestitution: CGFloat = 0.35
    static let floorRestitution: CGFloat = 0.22
    static let stopSpeed: CGFloat = 12

    private(set) var position: CGPoint = .zero
    private(set) var velocity: CGVector = .zero
    private(set) var isActive = false
    private var hasTouchedGround = false
    private var highestPreContactY: CGFloat = 0

    mutating func launch(from origin: CGPoint, velocity proposed: CGVector) {
        guard origin.x.isFinite && origin.y.isFinite,
              proposed.dx.isFinite && proposed.dy.isFinite else {
            stop(at: position)
            return
        }
        position = origin
        hasTouchedGround = false
        highestPreContactY = origin.y
        let speed = hypot(proposed.dx, proposed.dy)
        let scale = speed > Self.maximumSpeed ? Self.maximumSpeed / speed : 1
        velocity = CGVector(dx: proposed.dx * scale, dy: proposed.dy * scale)
        isActive = true
    }

    mutating func stop(at origin: CGPoint) {
        position = origin
        velocity = .zero
        isActive = false
    }

    mutating func constrain(to bounds: PetScreenBounds) {
        position = bounds.clamped(position)
    }

    mutating func advance(by elapsed: TimeInterval, within bounds: PetScreenBounds) -> StepResult {
        var result = StepResult()
        guard isActive, elapsed.isFinite && elapsed > 0 else { return result }
        let duration = min(elapsed, 1.0 / 15)
        let substeps = max(1, Int(ceil(duration / (1.0 / 120))))
        let dt = CGFloat(duration / Double(substeps))
        let range = bounds.originRange
        position = bounds.clamped(position)

        for _ in 0..<substeps {
            let grounded = position.y <= range.minY + 0.01 && velocity.dy == 0
            velocity.dx *= exp(-(grounded ? Self.groundFriction : Self.airDamping) * dt)
            if grounded {
                velocity.dy = 0
            } else {
                velocity.dy -= Self.gravity * dt
            }
            position.x += velocity.dx * dt
            position.y += velocity.dy * dt

            if position.x < range.minX {
                position.x = range.minX
                if velocity.dx < 0 { result.wallSide = .left; result.wallContactPosition = position; result.wallImpactSpeed = max(result.wallImpactSpeed, -velocity.dx); velocity.dx = -velocity.dx * Self.wallRestitution; result.didBounce = true }
            } else if position.x > range.maxX {
                position.x = range.maxX
                if velocity.dx > 0 { result.wallSide = .right; result.wallContactPosition = position; result.wallImpactSpeed = max(result.wallImpactSpeed, velocity.dx); velocity.dx = -velocity.dx * Self.wallRestitution; result.didBounce = true }
            }
            if position.y > range.maxY {
                position.y = range.maxY
                if velocity.dy > 0 { result.ceilingContactPosition = position; velocity.dy = -velocity.dy * Self.ceilingRestitution; result.didBounce = true }
            }
            if !hasTouchedGround { highestPreContactY = max(highestPreContactY, position.y) }
            if position.y < range.minY {
                position.y = range.minY
                if velocity.dy < 0 {
                    let impact = -velocity.dy
                    if !hasTouchedGround {
                        result.firstGroundImpact = LandingImpact(verticalSpeed: impact, horizontalSpeed: abs(velocity.dx),
                            dropHeight: max(0, highestPreContactY - range.minY))
                    }
                    result.landingSpeed = max(result.landingSpeed, impact)
                    velocity.dy = impact >= 160 ? impact * Self.floorRestitution : 0
                    result.didLand = true
                    hasTouchedGround = true
                }
            }
            if position.y <= range.minY + 0.01 && velocity.dy == 0 && abs(velocity.dx) < Self.stopSpeed {
                stop(at: CGPoint(x: position.x, y: range.minY))
                break
            }
        }
        result.phase = !isActive ? .settled :
            (position.y <= range.minY + 0.01 && velocity.dy == 0 ? .groundSlide :
                (hasTouchedGround ? .rebound : .airborne))
        return result
    }
}
