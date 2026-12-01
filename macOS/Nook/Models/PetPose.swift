import Foundation

enum PetPoseCategory: String, CaseIterable {
    case idle, sit, lie, sleep, interaction, angry, move, special, misc

    var title: String {
        switch self {
        case .idle: "待机"
        case .sit: "坐下"
        case .lie: "趴卧"
        case .sleep: "睡觉"
        case .interaction: "互动"
        case .angry: "生气"
        case .move: "移动"
        case .special: "特殊姿势"
        case .misc: "其他姿势"
        }
    }
}

enum PetProgrammaticEffect {
    case breathing, floating, subtleBreathing, slowBreathing, tremble, none
}

enum PetPosePrimaryCategory: String {
    case neutral, rest, sleep, emotion, interaction, locomotion, airborne, orientation, special
}

enum PetPosture: String {
    case standing, sitting, lying, crouching, airborne, backFacing, headOnly, unknown, fallen, restrained
}

enum PetLocomotionType: String {
    case none, walk, run, jump, hop, crawl, sneak
}

enum PetMovementDirection: String, CaseIterable {
    case none, up, upRight, right, downRight, down, downLeft, left, upLeft, any

    static let compass: [Self] = [.right, .upRight, .up, .upLeft, .left, .downLeft, .down, .downRight]

    var angle: CGFloat? {
        Self.compass.firstIndex(of: self).map { CGFloat($0) * .pi / 4 }
    }

    var unitVector: CGVector {
        guard let angle else { return .zero }
        return CGVector(dx: cos(angle), dy: sin(angle))
    }

    var horizontallyMirrored: Self {
        switch self {
        case .left: .right
        case .right: .left
        case .upLeft: .upRight
        case .upRight: .upLeft
        case .downLeft: .downRight
        case .downRight: .downLeft
        default: self
        }
    }

    var menuTitle: String {
        switch self {
        case .right: "向右行走"
        case .upRight: "向右上行走"
        case .up: "向上行走"
        case .upLeft: "向左上行走"
        case .left: "向左行走"
        case .downLeft: "向左下行走"
        case .down: "向下行走"
        case .downRight: "向右下行走"
        case .none: "停止移动"
        case .any: "任意方向"
        }
    }

    static func resolved(velocity: CGVector, previous: Self = .none, hysteresisDegrees: CGFloat = 7.5) -> Self {
        guard velocity.dx.isFinite, velocity.dy.isFinite, hypot(velocity.dx, velocity.dy) > 0.001 else { return .none }
        let angle = atan2(velocity.dy, velocity.dx)
        if let old = previous.angle,
           angularDistance(angle, old) <= .pi / 8 + min(15, max(0, hysteresisDegrees)) * .pi / 180 {
            return previous
        }
        let sector = Int(floor((angle + .pi / 8) / (.pi / 4)))
        return compass[(sector % 8 + 8) % 8]
    }

    static func angularDistance(_ a: CGFloat, _ b: CGFloat) -> CGFloat {
        abs(atan2(sin(a - b), cos(a - b)))
    }
}

enum PetEmotion: String {
    case neutral, angry, sleepy, bored, annoyed, surprised, happy, sad, playful, unknown
}

enum PetInteractionRole: String {
    case none, clickReaction, wakeReaction, dragReaction, landingReaction, angryReaction, happyReaction, specialReaction
}

// A pose is one still image, never an implicitly looping sequence.
struct PetPose {
    let id: String
    let imageName: String
    // Compatibility group for the existing scheduler; visual semantics are independent.
    let category: PetPoseCategory
    var weight: Double = 1
    var durationRange: ClosedRange<TimeInterval> = 6...15
    var allowMirroring = true
    var footBaseline: Double = 912.0 / 1024
    var scale: Double = 1
    var offsetX: Double = 0
    var offsetY: Double = 0
    var preferredProgrammaticEffect: PetProgrammaticEffect = .breathing
    var nativeFacing: PetFacing = .right
    var sourceName: String = ""
    var displayName: String = ""
    var primaryCategory: PetPosePrimaryCategory = .neutral
    var posture: PetPosture = .unknown
    var locomotionType: PetLocomotionType = .none
    var movementDirection: PetMovementDirection = .none
    // A still can serve multiple travel directions without becoming animation frames.
    var movementDirections: [PetMovementDirection] = []
    var emotion: PetEmotion = .neutral
    var interactionRole: PetInteractionRole = .none
    var preferredSpeedRange: ClosedRange<Double>? = nil
    // Strong perspective poses can opt out of adjacent-sector approximation.
    var directionMatchToleranceDegrees: Double = 45
    var isFullBody = true

    var poseID: String { id }
    var matchingDirections: [PetMovementDirection] {
        movementDirections.isEmpty ? [movementDirection] : movementDirections
    }

    func duration(unitRandom: Double = Double.random(in: 0..<1)) -> TimeInterval {
        let lower = durationRange.lowerBound.isFinite ? max(0.1, durationRange.lowerBound) : 6
        let upper = durationRange.upperBound.isFinite ? max(lower, durationRange.upperBound) : max(lower, 15)
        let unit = unitRandom.isFinite ? min(1, max(0, unitRandom)) : 0
        return lower + (upper - lower) * unit
    }
}
