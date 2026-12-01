import Foundation

enum PetBehaviorTiming {
    static let idle = 20.0...45.0
    static let sit = 18.0...35.0
    static let lie = 25.0...50.0
    static let sleep = 45.0...90.0
    static let decisionGap = 8.0...16.0
    static let throwRest = 2.0...4.0

    static func sample(_ range: ClosedRange<Double>, unit: Double) -> Double {
        let bounded = unit.isFinite ? min(1, max(0, unit)) : 0.5
        return range.lowerBound + (range.upperBound - range.lowerBound) * bounded
    }

    static func dwell(for pose: PetPose?, unit: Double) -> Double {
        switch pose?.category {
        case .idle: sample(idle, unit: unit)
        case .sit: sample(sit, unit: unit)
        case .lie: sample(lie, unit: unit)
        case .sleep: sample(sleep, unit: unit)
        default: pose?.duration(unitRandom: unit) ?? sample(idle, unit: unit)
        }
    }
}

enum PetPoseQuery: String {
    case neutral, sit, lieAwake, sleep, drowsy, interaction, surprised, annoyed, angry, shout
    case prepare, hop, dive, flight, landingRest, fallen, back, look, bored, settle

    func matches(_ pose: PetPose) -> Bool {
        guard pose.posture != .restrained else { return false }
        let full = pose.isFullBody && pose.posture != .headOnly
        switch self {
        case .neutral: return pose.primaryCategory == .neutral && pose.category == .idle
        case .sit: return pose.primaryCategory == .rest && pose.posture == .sitting
        case .lieAwake: return pose.posture == .lying && (pose.primaryCategory == .rest || pose.emotion == .bored) && pose.emotion != .sleepy
        case .sleep: return pose.primaryCategory == .sleep
        case .drowsy: return full && pose.emotion == .sleepy && pose.primaryCategory != .sleep
        case .interaction: return pose.primaryCategory == .interaction && pose.interactionRole == .clickReaction && pose.posture != .fallen
        case .surprised: return full && pose.emotion == .surprised
        case .annoyed: return full && pose.emotion == .annoyed && pose.posture != .lying
        case .angry: return full && pose.primaryCategory == .emotion && pose.emotion == .angry
        case .shout: return pose.posture == .headOnly && pose.emotion == .angry
        case .prepare: return pose.posture == .crouching && pose.primaryCategory == .emotion
        case .hop: return pose.primaryCategory == .airborne && (pose.locomotionType == .hop || (pose.locomotionType == .jump && pose.movementDirection == .any)) && pose.emotion != .sad
        case .dive: return pose.primaryCategory == .airborne && pose.movementDirection == .down
        case .flight: return pose.primaryCategory == .airborne && pose.movementDirection == .any && pose.emotion == .neutral
        case .landingRest: return pose.posture == .lying && pose.primaryCategory == .rest && pose.emotion != .sleepy
        case .fallen: return pose.posture == .fallen && pose.emotion != .playful
        case .back: return pose.primaryCategory == .orientation && pose.posture == .backFacing && pose.category == .special && full
        case .look: return pose.primaryCategory == .neutral && pose.posture == .sitting
        case .bored: return pose.emotion == .bored && pose.posture == .lying
        case .settle: return (PetPoseQuery.sit.matches(pose) || PetPoseQuery.look.matches(pose))
        }
    }
}

enum PetSequenceID: String, CaseIterable {
    case sit, lie, sleep, wake, clickWake, click, annoyed, angry, walk, run, flee, pounce, dive, recovery, back, look, bored
    var title: String {
        switch self {
        case .sit: "坐下休息"
        case .lie: "趴卧休息"
        case .sleep: "趴下睡觉"
        case .wake: "醒来"
        case .clickWake: "点击唤醒"
        case .click: "点击反应"
        case .annoyed: "不悦反应"
        case .angry: "生气反应"
        case .walk: "行走与停留"
        case .run: "跑动与停留"
        case .flee: "哭着跑开"
        case .pounce: "短扑"
        case .dive: "俯冲"
        case .recovery: "落地恢复"
        case .back: "转身背对"
        case .look: "抬头看看"
        case .bored: "无聊趴卧"
        }
    }
}

enum PetSequenceTrigger: String { case automatic, manual, click, naturalWake, dragWake, arrival, landing, drop }
enum PetImpulseKind { case pounce, dive }

struct PetBehaviorStep {
    enum Action {
        case pose(PetPoseQuery), poseID(String), hold, locomotion(PetLocomotionType), flee, impulse(PetImpulseKind)
    }
    let action: Action
    var durationRange: ClosedRange<TimeInterval>
    var activity: PetActivity = .idle
    var effect: PetProgrammaticEffect? = nil
    var interruptible = true
    var transition: TimeInterval = 0.12

    func duration(unit: Double) -> TimeInterval {
        let u = unit.isFinite ? min(1, max(0, unit)) : 0.5
        return durationRange.lowerBound + (durationRange.upperBound - durationRange.lowerBound) * u
    }
}

struct PetBehaviorSequence {
    let id: PetSequenceID
    var weight: Double
    let cooldown: TimeInterval
    let minimumIdleTime: TimeInterval
    var allowedFromStates: [PetPoseCategory] = [.idle]
    let steps: [PetBehaviorStep]

    static let defaults: [Self] = {
        func pose(_ query: PetPoseQuery, _ duration: ClosedRange<Double>, _ activity: PetActivity = .idle,
                  _ effect: PetProgrammaticEffect? = nil) -> PetBehaviorStep {
            .init(action: .pose(query), durationRange: duration, activity: activity, effect: effect,
                  transition: activity == .interaction ? 0.08 : 0.12)
        }
        let sit = pose(.sit, 2...4, .idle, .subtleBreathing)
        let wake = [pose(.drowsy, 1...2), sit]
        return [
            .init(id: .sit, weight: 20, cooldown: 30, minimumIdleTime: 8, steps: [pose(.sit, PetBehaviorTiming.sit, .idle, .subtleBreathing)]),
            .init(id: .lie, weight: 5, cooldown: 45, minimumIdleTime: 25, steps: [pose(.lieAwake, PetBehaviorTiming.lie), pose(.sit, 8...15)]),
            .init(id: .sleep, weight: 3, cooldown: 120, minimumIdleTime: 60, steps: [pose(.lieAwake, 8...16), pose(.sleep, PetBehaviorTiming.sleep, .idle, .slowBreathing)] + wake),
            .init(id: .wake, weight: 0, cooldown: 3, minimumIdleTime: 0, allowedFromStates: [.sleep,.lie,.idle], steps: wake),
            .init(id: .clickWake, weight: 0, cooldown: 2, minimumIdleTime: 0, allowedFromStates: [.sleep,.idle], steps: [pose(.interaction, 0.5...0.8, .interaction), pose(.annoyed, 0.5...1), pose(.neutral, 0.5...1)]),
            .init(id: .click, weight: 0, cooldown: 0, minimumIdleTime: 0, allowedFromStates: PetPoseCategory.allCases, steps: [pose(.interaction, 0.5...1.2, .interaction)]),
            .init(id: .annoyed, weight: 0, cooldown: 0, minimumIdleTime: 0, allowedFromStates: PetPoseCategory.allCases, steps: [pose(.annoyed, 0.7...1.2, .interaction), pose(.neutral, 0.5...1)]),
            .init(id: .angry, weight: 0, cooldown: 30, minimumIdleTime: 0, allowedFromStates: PetPoseCategory.allCases, steps: [pose(.annoyed, 0.5...1), pose(.angry, 1...2, .idle, .tremble), pose(.shout, 0.5...0.9), pose(.neutral, 0.8...1.3)]),
            .init(id: .walk, weight: 9, cooldown: 8, minimumIdleTime: 12, steps: [.init(action: .locomotion(.walk), durationRange: 6...6), pose(.settle, 8...15)]),
            .init(id: .run, weight: 1, cooldown: 18, minimumIdleTime: 35, steps: [.init(action: .locomotion(.run), durationRange: 6...6), pose(.neutral, 0.6...1.2, .landing), sit]),
            .init(id: .flee, weight: 0, cooldown: 12, minimumIdleTime: 0, allowedFromStates: PetPoseCategory.allCases, steps: [.init(action: .flee, durationRange: 5...5), pose(.neutral, 0.8...1.4, .landing), pose(.sit, 4...8, .idle, .subtleBreathing)]),
            .init(id: .pounce, weight: 0.6, cooldown: 35, minimumIdleTime: 45, steps: [pose(.prepare, 0.4...0.7), .init(action: .impulse(.pounce), durationRange: 2...2, interruptible: false), pose(.landingRest, 0.5...0.9, .landing), sit]),
            .init(id: .dive, weight: 0.15, cooldown: 55, minimumIdleTime: 60, steps: [pose(.prepare, 0.4...0.7), .init(action: .impulse(.dive), durationRange: 2...2, interruptible: false), pose(.landingRest, 0.6...1, .landing), sit]),
            .init(id: .recovery, weight: 0, cooldown: 2, minimumIdleTime: 0, allowedFromStates: PetPoseCategory.allCases, steps: [pose(.landingRest, 0.7...1.2, .landing), sit]),
            .init(id: .back, weight: 1, cooldown: 60, minimumIdleTime: 20, steps: [pose(.back, 4...8), pose(.neutral, 1...2)]),
            .init(id: .look, weight: 12, cooldown: 20, minimumIdleTime: 0, steps: [pose(.look, 12...24)]),
            .init(id: .bored, weight: 2, cooldown: 60, minimumIdleTime: 55, steps: [pose(.bored, 20...40), pose(.sit, 8...15)])
        ]
    }()
}

// One owner, one tick source. No delayed closures survive a cancellation.
struct PetSequencePlayer {
    private(set) var sequence: PetBehaviorSequence?
    private(set) var index = 0
    private(set) var remaining: TimeInterval = 0
    private(set) var generation: UInt64 = 0
    private(set) var trigger: PetSequenceTrigger = .automatic
    var step: PetBehaviorStep? { sequence.flatMap { index < $0.steps.count ? $0.steps[index] : nil } }
    var isActive: Bool { sequence != nil }

    mutating func start(_ sequence: PetBehaviorSequence, trigger: PetSequenceTrigger, unit: Double = Double.random(in: 0..<1)) {
        cancel()
        guard !sequence.steps.isEmpty else { return }
        self.sequence = sequence
        self.trigger = trigger
        remaining = sequence.steps[0].duration(unit: unit)
    }
    mutating func cancel() {
        generation &+= 1
        sequence = nil; index = 0; remaining = 0
    }
    // False means stale, still waiting, or complete; caller observes isActive.
    @discardableResult
    mutating func advance(by dt: TimeInterval, token: UInt64, waitingForMotion: Bool = false,
                          unit: Double = Double.random(in: 0..<1)) -> Bool {
        guard token == generation, isActive, dt.isFinite, dt > 0 else { return false }
        remaining -= dt
        guard remaining <= 0 && !waitingForMotion else { return false }
        return next(token: token, unit: unit)
    }
    @discardableResult
    mutating func next(token: UInt64, unit: Double = Double.random(in: 0..<1)) -> Bool {
        guard token == generation, let sequence else { return false }
        index += 1
        guard index < sequence.steps.count else { cancel(); return false }
        remaining = sequence.steps[index].duration(unit: unit)
        return true
    }
}

struct PetBehaviorRhythm {
    private(set) var time: TimeInterval = 0
    private(set) var idleDuration: TimeInterval = 0
    private(set) var cooldownUntil: [PetSequenceID: TimeInterval] = [:]
    private(set) var history: [PetSequenceID] = []
    private(set) var lastBehaviorTime: TimeInterval = 0
    private(set) var clickCount = 0
    private var lastClick: TimeInterval = -.infinity
    private(set) var lastMovementTime: TimeInterval = 0

    mutating func advance(by dt: TimeInterval, quiet: Bool) {
        guard dt.isFinite && dt > 0 else { return }
        time += dt
        if quiet { idleDuration += dt }
        if time - lastClick >= 8 { clickCount = 0 }
    }
    mutating func moved() { idleDuration = 0; lastMovementTime = time }
    mutating func record(_ sequence: PetBehaviorSequence) {
        cooldownUntil[sequence.id] = time + sequence.cooldown
        if history.last != sequence.id { history.append(sequence.id); history = Array(history.suffix(3)) }; lastBehaviorTime = time
        if sequence.id == .wake || sequence.id == .clickWake { cooldownUntil[.sleep] = time + 75 }
    }
    mutating func suppressSleep() { cooldownUntil[.sleep] = time + 75 }
    func isCooling(_ id: PetSequenceID) -> Bool { time < (cooldownUntil[id] ?? 0) }
    mutating func clicked() -> PetSequenceID {
        clickCount = time - lastClick < 8 ? clickCount + 1 : 1
        lastClick = time
        if clickCount >= 4 && !isCooling(.angry) { return .angry }
        return clickCount >= 2 ? .annoyed : .click
    }
    func weight(for sequence: PetBehaviorSequence, state: PetPoseCategory) -> Double {
        guard sequence.weight > 0, sequence.allowedFromStates.contains(state), idleDuration >= sequence.minimumIdleTime,
              !isCooling(sequence.id), history.last != sequence.id else { return 0 }
        var weight = sequence.weight
        if history.contains(sequence.id) { weight *= 0.35 }
        if sequence.id == .walk { weight *= time-lastMovementTime > 60 ? 1.4 : 0.65 }
        if [.lie,.sleep,.bored].contains(sequence.id) && idleDuration >= 75 { weight *= 1.5 }
        return weight
    }
}
