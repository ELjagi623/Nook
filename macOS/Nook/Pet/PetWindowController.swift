import AppKit
import SwiftUI

@MainActor
final class PetWindowController: NSObject {
    let panel: NSPanel
    let animator: PetAnimator
    private(set) var isPaused: Bool
    private(set) var isHidden = false
    private let positionStore: PetPositionStore
    private var timer: Timer?
    private var lastTick = ProcessInfo.processInfo.systemUptime
    private var pointer = PetPointerTracker()
    private(set) var physics = PetPhysics()
    private var behavior: PetBehavior = .idle
    private var behaviorRemaining: TimeInterval = 0
    private(set) var poseDwellRemaining: TimeInterval = 0
    private let randomUnit: () -> Double
    private let throwRecoveryPoseIDs: [String]
    private(set) var throwPhase: PetPhysics.MotionPhase?
    private(set) var lockedLandingPoseID: String?
    private(set) var throwRecoveryCount = 0
    private(set) var landingFeedbackCount = 0
    private(set) var throwLandingStrength: PetThrowLandingStrength?
    private(set) var throwLandingImpact: PetPhysics.LandingImpact?
    private var isUserThrowRecovery = false
    private let throwLandingPolicy: PetThrowLandingPolicy
    private var observedPoseID: String?
    private var poseChangedAt: TimeInterval = 0
    private(set) var actionCategory: PetPoseCategory = .idle
    private(set) var isManualAction = false
    private let behaviorOptions: [PetBehaviorOption]
    private var interactionDuration: TimeInterval = 0.8
    private(set) var locomotion = PetLocomotion()
    private(set) var locomotionMatch: PetLocomotionMatch?
    private(set) var recoveryCooldown: TimeInterval = 0
    private(set) var sequencePlayer = PetSequencePlayer()
    private(set) var rhythm = PetBehaviorRhythm()
    enum PhysicsSource { case userThrow, specialImpulse }
    private(set) var physicsSource: PhysicsSource?
    private var impulseBounds: PetScreenBounds?
    private var impulseOrigin: CGPoint?
    private var impactSpeed: CGFloat = 0
    private var wallReactionRemaining: TimeInterval = 0
    private let wallClimbPoseID: String?
    private(set) var wallClimb: PetWallClimb?
    private var dragWallSide: PetWallSide?
    private(set) var restingEdgeSide: PetWallSide?
    private var stationaryTransitionPending = false
    private var lastClimbTime: TimeInterval = -.infinity
    private(set) var throwBounds: PetScreenBounds?
    private(set) var throwProfileChangeCount = 0
    private var throwScreenFrame: CGRect?
    private var throwFloorY: CGFloat?
    private var throwFlightPoseID: String?
    private var throwTransitionPending = false
    private var wokeByDrag = false
    private var pressedWhileAngry = false
    private var fleeClickPoint: CGPoint?
    private var pausedReactionPose: PetPose?
    private var pausedReactionCategory: PetPoseCategory = .idle
    private let sequences: [PetBehaviorSequence]
    var activeSequenceID: PetSequenceID? { sequencePlayer.sequence?.id }
    var updateTimerCount: Int { timer == nil ? 0 : 1 }
    private var logicalOrigin: CGPoint = .zero
    private var isMenuOpen = false
    private var positionDirty = false
    private var saveElapsed: TimeInterval = 0

    init(character: PetCharacter, defaults: UserDefaults = .standard,
         randomUnit: @escaping () -> Double = { Double.random(in: 0..<1) },
         throwLandingPolicy: PetThrowLandingPolicy = PetThrowLandingPolicy()) {
        self.randomUnit = randomUnit
        self.throwLandingPolicy = throwLandingPolicy
        throwRecoveryPoseIDs = character.throwRecoveryPoseIDs
        wallClimbPoseID = character.wallClimbPoseID
        animator = PetAnimator(character: character)
        behaviorOptions = character.behaviorOptions
        sequences = character.behaviorSequences
        positionStore = PetPositionStore(defaults: defaults)
        isPaused = positionStore.isPaused
        let size = NSSize(width: 180, height: 180)
        panel = PetPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()
        panel.title = "Nook"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false

        let hostingView = PetHostingView(rootView: PetView(animator: animator))
        hostingView.controller = self
        hostingView.frame = NSRect(origin: .zero, size: size)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hostingView

        let frames = NSScreen.screens.map(\.visibleFrame)
        let restored = positionStore.restoredOrigin(visibleFrames: frames, windowSize: size,
                                                    visibleContent:animator.visibleRect(in:size))
        panel.setFrameOrigin(restored ?? defaultOrigin())
        logicalOrigin = panel.frame.origin
        poseDwellRemaining = PetBehaviorTiming.dwell(for: animator.currentPose, unit: randomUnit())
        behaviorRemaining = PetBehaviorTiming.sample(PetBehaviorTiming.decisionGap, unit: randomUnit())
        physics.stop(at: panel.frame.origin)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    func show() {
        isHidden = false
        updateMousePassthrough(at: NSEvent.mouseLocation)
        panel.orderFrontRegardless()
        guard timer == nil else { return }
        lastTick = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.002
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func shutdown() {
        timer?.invalidate()
        timer = nil
        cancelSequence()
        savePosition()
        NotificationCenter.default.removeObserver(self)
        panel.orderOut(nil)
    }

    // Hidden pets stop updating, exactly like the Windows build.
    func hide() {
        guard !isHidden else { return }
        pointerCanceled()
        savePosition()
        timer?.invalidate()
        timer = nil
        lastTick = ProcessInfo.processInfo.systemUptime
        panel.orderOut(nil)
        isHidden = true
    }

    // A paused pet still ages click streaks and cooldowns while no timer is running.
    func catchUpHiddenClock() {
        guard isHidden else { return }
        let now = ProcessInfo.processInfo.systemUptime
        advancePausedClock(by: now - lastTick)
        lastTick = now
    }

    func advancePausedClock(by elapsed: TimeInterval) {
        if isPaused && !isMenuOpen { rhythm.advance(by: elapsed, quiet: false) }
    }

    func toggleVisibility() {
        catchUpHiddenClock()
        if isHidden { show() } else { hide() }
    }

    func recall() {
        catchUpHiddenClock()
        pointerCanceled()
        resetPosition()
        if isHidden { show() }
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = now - lastTick
        lastTick = now
        advance(by: elapsed)
        updateMousePassthrough(at: NSEvent.mouseLocation)
    }

    // Only drawn pixels take the mouse; transparent margins click through to windows below.
    func acceptsMouse(atScreenPoint point: CGPoint) -> Bool {
        let local = CGPoint(x: point.x - panel.frame.minX, y: panel.frame.maxY - point.y)
        return animator.containsVisiblePixel(atViewPoint: local, in: panel.frame.size)
    }

    func updateMousePassthrough(at point: CGPoint) {
        let passThrough = !pointer.isPressed && !isMenuOpen && !acceptsMouse(atScreenPoint: point)
        if panel.ignoresMouseEvents != passThrough { panel.ignoresMouseEvents = passThrough }
    }

    func advance(by elapsed: TimeInterval) {
        guard elapsed.isFinite && elapsed > 0 && !isMenuOpen else { return }
        let dt = min(1.0 / 15, elapsed)
        let quiet = !isPaused && !pointer.isPressed && !physics.isActive && !locomotion.isActive &&
            (actionCategory == .idle || actionCategory == .sit || actionCategory == .lie) && animator.activity == .idle
        rhythm.advance(by: dt, quiet: quiet)
        if !isPaused && !pointer.isPressed {
            recoveryCooldown = max(0, recoveryCooldown - dt)
            if let phase = wallClimb?.phase, phase != .approaching {
                advanceWallClimb(by:dt)
            } else if physics.isActive {
                let source = physicsSource
                let result = physics.advance(by: dt, within: impulseBounds ?? currentBounds())
                if source == .userThrow { logThrowContacts(result) }
                impactSpeed = max(impactSpeed, result.landingSpeed)
                move(to: physics.position)
                if source == .userThrow {
                    advanceThrowPresentation(result, by: dt)
                } else if source == .specialImpulse && (result.didLand || impulseOrigin.map { abs(physics.position.x-$0.x) >= 120 } == true) {
                    physics.stop(at: physics.position)
                }
                if !physics.isActive {
                    physicsSource = nil; impulseBounds = nil; impulseOrigin = nil
                    recoveryCooldown = PetLocomotion.recoveryDuration
                    if source == .specialImpulse { nextSequenceStep() }
                    else { finishUserThrow() }
                    savePosition()
                }
            } else if locomotion.isActive {
                let oldDirection = locomotion.direction
                if locomotion.advance(by: dt, within: currentBounds()) {
                    move(to: locomotion.position)
                    logLocomotion("end")
                    rhythm.moved()
                    if wallClimb?.phase == .approaching { attachToWall() }
                    else if tryFleeWallClimb() || tryAutomaticWallClimb() { }
                    else if sequencePlayer.isActive { nextSequenceStep() }
                    else { startArrival(type: locomotion.type) }
                } else {
                    move(to: locomotion.position)
                    if oldDirection != locomotion.direction { matchLocomotionPose() }
                }
            } else if sequencePlayer.isActive {
                advanceSequence(by: dt)
            } else if animator.activity == .interaction || animator.activity == .landing {
                if animator.activityElapsed >= feedbackDuration { finishFeedback() }
            } else {
                behaviorRemaining -= dt
                if !isManualAction && actionCategory == .idle { poseDwellRemaining = max(0, poseDwellRemaining - dt) }
                if behaviorRemaining <= 0 && (isManualAction || actionCategory != .idle || poseDwellRemaining <= 0) {
                    if actionCategory == .sleep { startSequence(.wake, trigger: .naturalWake) }
                    else if isManualAction || actionCategory != .idle { beginIdle() }
                    else { chooseAndStartSequence() }
                }
            }
        } else if !pointer.isPressed && sequencePlayer.isActive && sequencePlayer.trigger == .click && activeSequenceID != .flee {
            advanceSequence(by: dt)
        } else if !pointer.isPressed && !sequencePlayer.isActive,
                  !physics.isActive && throwPhase == nil,
                  (animator.activity == .interaction || animator.activity == .landing), animator.activityElapsed >= feedbackDuration {
            finishFeedback()
        }

        let manualFeedback = sequencePlayer.trigger == .click && sequencePlayer.isActive || pointer.isDragging || animator.activity == .interaction || animator.activity == .landing
        let frozenThrow = isPaused && (throwPhase != nil || wallClimb != nil || activeSequenceID == .flee) && !pointer.isDragging
        if !frozenThrow && (!isPaused || manualFeedback || animator.previousSprite != nil) {
            let velocity = pointer.isDragging ? pointer.velocity : (physics.isActive ? physics.velocity : locomotion.velocity)
            animator.advance(by: dt, velocity: velocity, animate: !isPaused || manualFeedback)
        }
        if physicsSource == .userThrow && throwTransitionPending && animator.previousSprite == nil {
            updateThrowBounds()
        }
        if stationaryTransitionPending && animator.previousSprite == nil { stationaryTransitionPending = false }
        if !physics.isActive && !locomotion.isActive && wallClimb == nil && throwPhase == nil && !pointer.isPressed {
            move(to:currentBounds().clamped(panel.frame.origin))
        }
        tracePoseChange()
        saveElapsed += dt
        if positionDirty && saveElapsed >= 2 { savePosition() }
    }

    private var feedbackDuration: TimeInterval {
        animator.activity == .interaction ? interactionDuration : 0.65
    }

    private func stopMotion() {
        logicalOrigin = panel.frame.origin
        physics.stop(at: logicalOrigin)
        physicsSource = nil; impulseBounds = nil; impulseOrigin = nil
        throwPhase = nil; lockedLandingPoseID = nil; wallReactionRemaining = 0
        throwLandingStrength = nil; throwLandingImpact = nil; isUserThrowRecovery = false
        throwBounds = nil; throwScreenFrame = nil; throwFloorY = nil; throwFlightPoseID = nil
        throwTransitionPending = false; animator.throwRotationOverride = nil
        if let side = wallClimb?.side { restingEdgeSide = side }
        wallClimb = nil; animator.wallRotation = 0
        dragWallSide = nil; stationaryTransitionPending = false
        locomotion.stop(at: logicalOrigin)
        locomotionMatch = nil
        behavior = .idle
    }

    func beginIdle(keepingPose: Bool = false) {
        cancelSequence()
        stopMotion()
        actionCategory = .idle
        isManualAction = false
        let current = animator.currentPose
        let canKeep = current.map {
            [.idle,.sit,.lie].contains($0.category) && [.neutral,.rest,.orientation].contains($0.primaryCategory) &&
                $0.posture != .restrained && $0.emotion != .sleepy
        } ?? false
        let next = keepingPose && canKeep ? current :
            (animator.choosePose(in: [.idle], excluding: current?.id, unitRandom: randomUnit()) ?? animator.defaultPose)
        let shown = showStationaryPose(next)
        animator.setActivity(.idle)
        poseDwellRemaining = PetBehaviorTiming.dwell(for: shown, unit: randomUnit())
        behaviorRemaining = PetBehaviorTiming.sample(PetBehaviorTiming.decisionGap, unit: randomUnit())
        if positionDirty { savePosition() }
    }

    func beginWalk(manual: Bool = false) {
        beginLocomotion(type: .walk, manual: manual)
    }

    private var canStartLocomotion: Bool {
        !isPaused && !pointer.isPressed && !physics.isActive && wallClimb == nil && recoveryCooldown <= 0 &&
        animator.activity != .interaction && animator.activity != .landing &&
        actionCategory != .sleep && actionCategory != .lie && actionCategory != .sit
    }

    @discardableResult
    func beginLocomotion(type: PetLocomotionType = .walk, direction: PetMovementDirection? = nil,
                         manual: Bool = false, speedUnit: Double? = nil, fromSequence: Bool = false,
                         toEdge: Bool = false, posePool: [PetPose]? = nil) -> Bool {
        guard canStartLocomotion, wallClimb == nil,
              type == .walk || type == .run,
              manual || (actionCategory == .idle && !isManualAction) else { return false }
        let origin = panel.frame.origin
        // Same injectable random source as the Windows build.
        let sampled = speedUnit ?? randomUnit()
        let unit = sampled.isFinite ? min(1,max(0,sampled)) : 0.5
        let speeds = PetLocomotion.speedRange(for:type)
        let provisionalSpeed = CGFloat(PetBehaviorTiming.sample(speeds,unit:unit))
        let duration = type == .walk ? PetBehaviorTiming.sample(PetLocomotion.walkDuration,unit:randomUnit()) : 5
        let bounds = currentBounds()
        let distance = toEdge ? max(bounds.originRange.width,bounds.originRange.height)*2 : provisionalSpeed*CGFloat(duration)
        let roughTarget = direction.flatMap { PetLocomotion.directedTarget(from:origin,direction:$0,distance:distance,within:bounds) }
            ?? (direction == nil ? PetLocomotion.nearbyTarget(from:origin,within:bounds,
                  maximumDistance:max(PetLocomotion.minimumDistance,distance),random:randomUnit) : nil)
        guard let roughTarget else { return false }
        let resolved = PetMovementDirection.resolved(velocity:CGVector(dx:roughTarget.x-origin.x,dy:roughTarget.y-origin.y))
        let match = PetLocomotionPoseSelector.select(from:posePool ?? animator.availablePoses,defaultPose:animator.defaultPose,
                                                    type:type,direction:resolved,unitRandom:randomUnit())
        var speed = provisionalSpeed
        if let preferred = match.pose?.preferredSpeedRange,preferred.lowerBound.isFinite,preferred.upperBound.isFinite,preferred.lowerBound > 0 {
            speed = CGFloat(PetBehaviorTiming.sample(preferred,unit:unit))
            speed = min(CGFloat(speeds.upperBound),max(CGFloat(speeds.lowerBound),speed))
        }
        let travelBounds = boundsForPose(match.pose,mirrored:match.mirrored)
        let length = hypot(roughTarget.x-origin.x,roughTarget.y-origin.y)
        let desired = toEdge ? max(travelBounds.originRange.width,travelBounds.originRange.height)*2 : speed*CGFloat(duration)
        let vector = CGVector(dx:(roughTarget.x-origin.x)/length,dy:(roughTarget.y-origin.y)/length)
        let target = travelBounds.clamped(CGPoint(x:origin.x+vector.dx*desired,y:origin.y+vector.dy*desired))
        let travelOrigin = travelBounds.clamped(origin)
        var plan = PetLocomotion()
        let limit = toEdge ? Double(hypot(target.x-origin.x,target.y-origin.y)/speed)+0.2 : (type == .walk ? PetLocomotion.maximumDuration : 5)
        guard plan.start(from:travelOrigin,target:target,speed:speed,type:type,within:travelBounds,durationLimit:limit) else { return false }
        if !fromSequence { cancelSequence() }
        stopMotion()
        rhythm.moved(); actionCategory = .move; isManualAction = manual; behavior = .walk
        locomotion = plan; locomotionMatch = match
        behaviorRemaining = limit
        applyLocomotionMatch(match); animator.setActivity(.walk)
        move(to:travelOrigin)
        logLocomotion("start")
        return true
    }

    private func applyLocomotionMatch(_ match: PetLocomotionMatch) {
        if abs(locomotion.velocity.dx) > 0.001 { animator.setFacing(locomotion.velocity.dx < 0 ? .left : .right) }
        animator.showPose(match.pose, mirrored: match.pose == nil ? nil : match.mirrored)
    }

    private func matchLocomotionPose() {
        let match = PetLocomotionPoseSelector.select(from: animator.availablePoses, defaultPose: animator.defaultPose,
                                                    type: locomotion.type, direction: locomotion.direction)
        locomotionMatch = match
        applyLocomotionMatch(match)
        logLocomotion("direction")
    }

    private func logLocomotion(_ event: String) {
        #if DEBUG
        let poseID = locomotionMatch?.pose?.id ?? "fallback"
        let reason = locomotionMatch?.reason.rawValue ?? "none"
        print("[Nook locomotion] \(event) target=\(String(describing: locomotion.targetPoint)) velocity=\(locomotion.velocity) " +
              "angle=\(atan2(locomotion.velocity.dy, locomotion.velocity.dx)) direction=\(locomotion.direction.rawValue) " +
              "pose=\(poseID) mirrored=\(locomotionMatch?.mirrored ?? false) type=\(locomotion.type.rawValue) match=\(reason)")
        #endif
    }

    private var climbPose: PetPose? {
        animator.availablePoses.first { $0.id == wallClimbPoseID && $0.isFullBody && $0.posture != .restrained }
    }

    private var canStartClimb: Bool {
        climbPose != nil && !isPaused && !pointer.isPressed && !physics.isActive &&
            actionCategory != .sleep && animator.activity != .interaction
    }

    @discardableResult
    func beginWallClimb(side: PetWallSide, upward: Bool, manual: Bool = true) -> Bool {
        guard canStartClimb else { return false }
        cancelSequence(); stopMotion()
        actionCategory = .idle; isManualAction = false
        let bounds = currentBounds().originRange
        let edgeX = side == .left ? bounds.minX : bounds.maxX
        let needsApproach = abs(panel.frame.minX-edgeX) > 40
        if needsApproach && !beginLocomotion(direction:side == .left ? .left : .right,manual:true,toEdge:true) { return false }
        wallClimb = PetWallClimb(side:side,upward:upward)
        isManualAction = manual; actionCategory = .move
        lastClimbTime = rhythm.time
        if !needsApproach { attachToWall() }
        logEvent("climbStart side=\(side.rawValue) upward=\(upward) manual=\(manual)")
        return wallClimb != nil
    }

    private func worldOutline(animated: Bool = false) -> CGRect {
        animator.visibleRect(in:panel.frame.size,animated:animated).offsetBy(dx:panel.frame.minX,dy:panel.frame.minY)
    }

    private func screenFrame(at point: CGPoint? = nil) -> CGRect {
        // A hidden panel has no screen of its own, so fall back to the one under its centre.
        let center = CGPoint(x: panel.frame.midX, y: panel.frame.midY)
        let screen = point.flatMap { p in NSScreen.screens.first { $0.frame.contains(p) } }
            ?? panel.screen ?? NSScreen.screens.first { $0.frame.contains(center) }
            ?? NSScreen.main ?? NSScreen.screens.first
        return screen?.visibleFrame ?? .zero
    }

    private func beginDropHang(side: PetWallSide, outline: CGRect) -> Bool {
        guard let selected = climbPose else { return false }
        cancelSequence(); stopMotion()
        restingEdgeSide = side
        wallClimb = PetWallClimb(side:side,upward:true,isPlaced:true,phase:.holding,
            remaining:PetBehaviorTiming.sample(PetEdgePlacementPolicy.hangDuration,unit:randomUnit()))
        actionCategory = .special; isManualAction = false
        // Switching a normal drag image into a rotated wall layout must not rotate its old layer.
        animator.showPose(selected,mirrored:side == .right,crossfade:false)
        animator.wallRotation = side == .left ? 90 : -90
        animator.effectOverride = PetProgrammaticEffect.none; animator.setActivity(.idle)
        let bounds = currentBounds(), content = animator.visibleRect(in:panel.frame.size)
        let x = side == .left ? bounds.originRange.minX : bounds.originRange.maxX
        move(to:bounds.clamped(CGPoint(x:x,y:outline.midY-content.midY)))
        lastClimbTime = rhythm.time
        logEvent("dropHangAttached duration=\(wallClimb!.remaining)")
        return true
    }

    private func beginCornerDrop(side: PetWallSide) {
        cancelSequence(); stopMotion()
        restingEdgeSide = side
        recoveryCooldown = PetLocomotion.recoveryDuration
        let selected = uprightLandingPose()
        let definition = PetBehaviorSequence(id: .recovery, weight: 0, cooldown: 2, minimumIdleTime: 0,
            allowedFromStates: PetPoseCategory.allCases,
            steps: [.init(action: .poseID(selected?.id ?? ""), durationRange: 0.65...0.65, activity: .landing)])
        sequencePlayer.start(definition, trigger: wokeByDrag ? .dragWake : .drop, unit: randomUnit())
        rhythm.record(definition)
        applySequenceStep()
    }

    @discardableResult
    private func showStationaryPose(_ requested: PetPose?, transition: TimeInterval = 0.12) -> PetPose? {
        var selected = requested ?? animator.defaultPose
        guard let pose = selected, pose.isFullBody, pose.posture == .sitting,
              [.neutral,.rest].contains(pose.primaryCategory) else {
            animator.showPose(selected,transition:transition); return selected
        }
        restingEdgeSide = PetEdgePlacementPolicy.side(for:worldOutline(),in:screenFrame(),retaining:restingEdgeSide)
        guard let side = restingEdgeSide else {
            animator.showPose(selected,transition:transition); return selected
        }
        let inward: PetFacing = side == .left ? .right : .left
        if !pose.allowMirroring && pose.nativeFacing != inward {
            let alternatives = animator.availablePoses.filter {
                $0.isFullBody && $0.posture == .sitting && [.neutral,.rest].contains($0.primaryCategory) &&
                    ($0.allowMirroring || $0.nativeFacing == inward)
            }
            let index = WeightedSelection.index(weights:alternatives.map(\.weight),unitRandom:randomUnit())
            guard let index else { animator.showPose(selected,transition:transition); return selected }
            selected = alternatives[index]
        }
        animator.setMirrorOverride(animator.mirrorScale < 0)
        animator.setFacing(inward)
        animator.showPose(selected,transition:transition,mirrored:selected?.nativeFacing != inward)
        stationaryTransitionPending = animator.previousSprite != nil
        if !physics.isActive { move(to:currentBounds().clamped(panel.frame.origin)) }
        logEvent("edgeSit side=\(side.rawValue) facing=\(inward == .right ? "right" : "left") selected=\(selected?.id ?? "fallback")")
        return selected
    }

    private func sideAtWall() -> PetWallSide? {
        let range = currentBounds().originRange
        if abs(panel.frame.minX-range.minX) <= 2 { return .left }
        if abs(panel.frame.minX-range.maxX) <= 2 { return .right }
        return nil
    }

    private func tryFleeWallClimb() -> Bool {
        guard activeSequenceID == .flee, sequencePlayer.index == 0,
              fleePose != nil, let side = sideAtWall() else { return false }
        // Keep the click sequence and token: the climb is part of the same escape.
        wallClimb = PetWallClimb(side:side,upward:randomUnit() < 0.5,isCrying:true)
        lastClimbTime = rhythm.time
        attachToWall()
        logEvent("cryClimbStart side=\(side.rawValue)")
        return true
    }

    private func tryAutomaticWallClimb() -> Bool {
        guard locomotion.type == .walk, !isManualAction, climbPose != nil, rhythm.time-lastClimbTime >= PetWallClimb.cooldown else { return false }
        let range = currentBounds().originRange
        let side: PetWallSide?
        if abs(panel.frame.minX-range.minX) <= 2 { side = .left }
        else if abs(panel.frame.minX-range.maxX) <= 2 { side = .right }
        else { side = nil }
        guard let side,randomUnit() < PetWallClimb.automaticChance else { return false }
        return beginWallClimb(side:side,upward:randomUnit() < 0.5,manual:false)
    }

    private func attachToWall() {
        guard var climb = wallClimb,let selected = (climb.isCrying ? fleePose : climbPose) else { finishWallClimb(); return }
        locomotion.stop(at:panel.frame.origin)
        let facing: PetFacing = climb.side == .left ? .left : .right
        animator.showPose(selected,mirrored:climb.isCrying ? selected.nativeFacing != facing : climb.side == .right)
        animator.wallRotation = (climb.upward ? 90 : -90) * (climb.side == .left ? 1 : -1)
        animator.effectOverride = PetProgrammaticEffect.none; animator.setActivity(.idle)
        guard climb.attach(from:currentBounds().clamped(panel.frame.origin),within:currentBounds(),unit:randomUnit()) else { finishWallClimb(); return }
        animator.wallRotation = (climb.upward ? 90 : -90) * (climb.side == .left ? 1 : -1)
        wallClimb = climb
        let range = currentBounds().originRange
        move(to:currentBounds().clamped(CGPoint(x:climb.side == .left ? range.minX : range.maxX,y:panel.frame.minY)))
        logEvent("climbAttached upward=\(climb.upward) targetY=\(climb.targetY) speed=\(climb.speed)")
    }

    private func advanceWallClimb(by dt: TimeInterval) {
        guard var climb = wallClimb else { return }
        if climb.phase == .holding {
            climb.remaining -= dt
            wallClimb = climb
            if climb.remaining <= 0 { finishWallClimb() }
            return
        }
        let (next,done) = climb.advance(from:logicalOrigin,by:dt,within:currentBounds())
        wallClimb = climb; move(to:next)
        if done { finishWallClimb() }
    }

    func finishWallClimb(immediately: Bool = false) {
        if var climb = wallClimb, climb.isCrying {
            if climb.phase == .climbing && !immediately {
                climb.phase = .holding
                climb.remaining = PetBehaviorTiming.sample(3...7,unit:randomUnit())
                wallClimb = climb
                if let selected = climbPose { animator.showPose(selected,mirrored:climb.side == .right) }
                animator.effectOverride = PetProgrammaticEffect.none
                animator.setActivity(.idle)
                let range = currentBounds().originRange
                move(to:currentBounds().clamped(CGPoint(x:climb.side == .left ? range.minX : range.maxX,y:panel.frame.minY)))
                logEvent("cryClimbHold duration=\(climb.remaining)")
                return
            }
            wallClimb = nil; animator.wallRotation = 0
            locomotion.stop(at:panel.frame.origin)
            lastClimbTime = rhythm.time
            nextSequenceStep()
            // Leaving a wall is a quiet release, not a new ground impact.
            animator.setActivity(.idle)
            animator.effectOverride = PetProgrammaticEffect.none
            move(to:currentBounds().clamped(panel.frame.origin))
            logEvent("cryClimbRecovery")
            return
        }
        if let side = wallClimb?.side { restingEdgeSide = side }
        logEvent(wallClimb?.isPlaced == true ? "dropHangEnd" : "climbEnd")
        lastClimbTime = rhythm.time
        beginIdle()
        startSequence(.sit,trigger:.arrival)
    }

    func previewPose(id: String) {
        guard !pointer.isPressed,!physics.isActive,
              let selected = animator.availablePoses.first(where: { $0.id == id }) else { return }
        cancelSequence(); stopMotion()
        actionCategory = selected.category; isManualAction = true
        behaviorRemaining = PetBehaviorTiming.dwell(for:selected,unit:randomUnit())
        showStationaryPose(selected); animator.setActivity(.idle)
    }

    func previewPose(in category: PetPoseCategory, manual: Bool = true) {
        guard !pointer.isPressed && !physics.isActive,
              animator.activity != .interaction || category == .interaction else { return }
        if category == .interaction { interact(); return }
        guard let selected = animator.choosePose(in: [category], excluding: animator.currentPose?.id, unitRandom: randomUnit()) else { return }
        if category == .move && !isPaused { beginWalk(manual: manual); return }
        cancelSequence()
        stopMotion()
        actionCategory = category
        isManualAction = manual
        behaviorRemaining = PetBehaviorTiming.dwell(for: selected, unit: randomUnit())
        showStationaryPose(selected)
        animator.setActivity(.idle)
    }

    private var isAngry: Bool {
        activeSequenceID == .angry || animator.currentPose.map { $0.primaryCategory == .emotion && $0.emotion == .angry } == true
    }

    private var fleePose: PetPose? {
        animator.availablePoses.first { $0.primaryCategory == .locomotion && $0.locomotionType == .run && $0.emotion == .sad && $0.isFullBody }
    }

    func interact(at point: CGPoint? = nil, angryAtPress: Bool = false) {
        guard !pointer.isPressed && !physics.isActive && activeSequenceID != .flee else { return }
        if (angryAtPress || isAngry), fleePose != nil {
            startSequence(.flee, trigger: .click, interactionPoint: point)
            return
        }
        if isPaused && pausedReactionPose == nil { pausedReactionPose = animator.currentPose; pausedReactionCategory = actionCategory }
        let sleeping = actionCategory == .sleep
        if sleeping { pausedReactionPose = nil }
        let reaction = rhythm.clicked()
        if sleeping { rhythm.suppressSleep() }
        startSequence(sleeping ? .clickWake : reaction, trigger: .click)
    }

    private func beginFleeMovement() -> Bool {
        guard let selected = fleePose else { return false }
        let origin = panel.frame.origin
        let visibleCenter = origin.x + animator.visibleRect(in:panel.frame.size).midX
        let left = boundsForPose(selected,mirrored:selected.nativeFacing != .left)
        let right = boundsForPose(selected,mirrored:selected.nativeFacing != .right)
        let leftRoom = max(0,origin.x-left.originRange.minX)
        let rightRoom = max(0,right.originRange.maxX-origin.x)
        let clickX = fleeClickPoint?.x ?? visibleCenter
        var direction: PetMovementDirection = clickX < visibleCenter ? .right : .left
        if abs(clickX-visibleCenter) < 1 { direction = rightRoom > leftRoom ? .right : .left }
        let preferredRoom = direction == .left ? leftRoom : rightRoom
        let alternateRoom = direction == .left ? rightRoom : leftRoom
        if preferredRoom < 80 && alternateRoom > preferredRoom { direction = direction == .left ? .right : .left }
        recoveryCooldown = 0
        animator.setActivity(.idle)
        return beginLocomotion(type:.run,direction:direction,fromSequence:true,posePool:[selected])
    }

    private func finishFeedback() { beginIdle() }

    func chooseAutomaticBehavior(unitRandom: Double = Double.random(in: 0..<1)) -> PetBehavior {
        let options = behaviorOptions.filter { option in
            switch option.behavior {
            case .idle, .turn, .walk: return true
            case .sit: return !animator.poses(in: .sit).isEmpty
            case .lie: return !animator.poses(in: .lie).isEmpty
            case .sleep: return !animator.poses(in: .sleep).isEmpty
            case .special: return animator.availablePoses.contains { $0.category == .special || $0.category == .angry }
            }
        }
        let index = WeightedSelection.index(weights: options.map(\.weight), unitRandom: unitRandom)
        return index.map { options[$0].behavior } ?? .idle
    }

    func beginBehavior(_ value: PetBehavior) {
        guard !isPaused && !pointer.isPressed && !physics.isActive && actionCategory == .idle && !isManualAction else { return }
        let id: PetSequenceID? = switch value {
        case .idle: nil
        case .turn: .back
        case .walk: .walk
        case .sit: .sit
        case .lie: .lie
        case .sleep: .sleep
        case .special: .look
        }
        if let id { startSequence(id, trigger: .automatic) } else { beginIdle() }
    }

    private func pose(for query: PetPoseQuery) -> PetPose? {
        let pool = animator.availablePoses.filter { query.matches($0) }
        let alternatives = pool.filter { $0.id != animator.currentPose?.id }
        let choices = alternatives.isEmpty ? pool : alternatives
        return WeightedSelection.index(weights: choices.map(\.weight), unitRandom: randomUnit()).map { choices[$0] }
    }

    private func showSemanticPose(_ query: PetPoseQuery, activity: PetActivity, transition: TimeInterval = 0.12) {
        if let selected = pose(for: query) { animator.showPose(selected, transition: transition) }
        animator.setActivity(activity)
    }

    func sequenceAvailable(_ sequence: PetBehaviorSequence) -> Bool {
        let required: PetPoseQuery? = switch sequence.id {
        case .sit: .sit
        case .lie, .sleep: .lieAwake
        case .pounce: .hop
        case .dive: .dive
        case .back: .back
        case .look: .look
        case .bored: .bored
        default: nil
        }
        if let required, !animator.availablePoses.contains(where: required.matches) { return false }
        if sequence.id == .flee { return fleePose != nil }
        return sequence.id != .sleep || animator.availablePoses.contains(where: PetPoseQuery.sleep.matches)
    }

    @discardableResult
    func startSequence(_ id: PetSequenceID, trigger: PetSequenceTrigger, durationUnit: Double? = nil, interactionPoint: CGPoint? = nil) -> Bool {
        guard !pointer.isPressed && !physics.isActive, !isPaused || trigger == .click,
              let definition = sequences.first(where: { $0.id == id }), sequenceAvailable(definition) else { return false }
        if trigger == .manual && (animator.activity == .interaction || sequencePlayer.isActive && sequencePlayer.trigger == .click) { return false }
        if trigger == .automatic && sequencePlayer.step?.interruptible == false { return false }
        if trigger == .automatic {
            guard !sequencePlayer.isActive && recoveryCooldown <= 0 &&
                rhythm.weight(for: definition, state: actionCategory) > 0 else { return false }
        }
        cancelSequence()
        stopMotion()
        isManualAction = trigger == .manual
        fleeClickPoint = id == .flee ? interactionPoint : nil
        sequencePlayer.start(definition, trigger: trigger, unit: durationUnit ?? randomUnit())
        rhythm.record(definition)
        applySequenceStep()
        logSequence("start")
        return true
    }

    func cancelSequence() {
        if let definition = sequencePlayer.sequence { rhythm.record(definition) }
        if sequencePlayer.isActive { stopMotion() }
        sequencePlayer.cancel()
        fleeClickPoint = nil
        animator.effectOverride = nil
    }

    private func applySequenceStep() {
        guard let step = sequencePlayer.step else { return }
        switch step.action {
        case .pose(let query):
            let selected = pose(for: query) ?? (query == .sleep ? nil : animator.defaultPose)
            actionCategory = query == .sleep ? .sleep :
                ([PetPoseQuery.lieAwake,.drowsy,.bored].contains(query) ? .lie : (query == .sit ? .sit : .idle))
            showStationaryPose(selected, transition: step.transition)
            animator.effectOverride = step.effect
            animator.setActivity(step.activity)
            if query == .sleep { rhythm.moved() }
        case .poseID(let id):
            let selected = animator.availablePoses.first { $0.id == id } ?? animator.defaultPose
            showStationaryPose(selected, transition: step.transition)
            animator.effectOverride = step.effect
            animator.setActivity(step.activity)
            actionCategory = selected?.category ?? .idle
        case .hold:
            animator.effectOverride = step.effect
            animator.setActivity(step.activity)
            actionCategory = .idle
        case .locomotion(let type):
            actionCategory = .idle
            if !beginLocomotion(type: type, manual: sequencePlayer.trigger == .manual, fromSequence: true) { nextSequenceStep() }
        case .flee:
            actionCategory = .idle
            if !isPaused && !beginFleeMovement() { nextSequenceStep() }
        case .impulse(let kind):
            if !beginImpulse(kind) { beginIdle() }
        }
        if isUserThrowRecovery && sequencePlayer.index == 1 { logEvent("throwRecoveryUpright") }
        logSequence("step")
    }

    private func finishSequence(_ definition: PetBehaviorSequence?) {
        if let definition { rhythm.record(definition) }
        if isUserThrowRecovery { logEvent("throwRecoveryComplete") }
        beginIdle(keepingPose: true)
        if isPaused, let previous = pausedReactionPose {
            animator.showPose(previous)
            actionCategory = pausedReactionCategory
        }
        pausedReactionPose = nil
    }

    private func advanceSequence(by dt: TimeInterval) {
        let definition = sequencePlayer.sequence
        let token = sequencePlayer.generation
        if sequencePlayer.advance(by: dt, token: token, unit: sequencePlayer.remaining <= dt ? randomUnit() : 0.5) { applySequenceStep() }
        else if !sequencePlayer.isActive {
            finishSequence(definition)
        }
    }

    private func nextSequenceStep() {
        let definition = sequencePlayer.sequence
        if sequencePlayer.next(token: sequencePlayer.generation, unit: randomUnit()) { applySequenceStep() }
        else {
            finishSequence(definition)
        }
    }

    func chooseAndStartSequence(unitRandom: Double? = nil) {
        guard !isPaused && !pointer.isPressed && !physics.isActive && !sequencePlayer.isActive && recoveryCooldown <= 0 else { return }
        let choices = sequences.filter { sequenceAvailable($0) }
        // Idle itself remains the largest single quiet choice.
        let weights = [35.0] + choices.map { rhythm.weight(for: $0, state: actionCategory) }
        guard let index = WeightedSelection.index(weights: weights, unitRandom: unitRandom ?? randomUnit()), index > 0,
              startSequence(choices[index-1].id, trigger: .automatic) else { beginIdle(keepingPose: randomUnit() < 0.65); return }
    }

    private func startArrival(type: PetLocomotionType) {
        guard let definition = sequences.first(where: { $0.id == (type == .run ? .run : .walk) }) else { beginIdle(); return }
        stopMotion()
        sequencePlayer.start(definition, trigger: .arrival, unit: randomUnit())
        rhythm.record(definition)
        // Skip the travel step; use the very same follow-up as a full behavior.
        nextSequenceStep()
    }

    private func showThrowFlight(initialVelocity: CGVector? = nil) {
        let selected = animator.availablePoses.first { $0.id == throwFlightPoseID } ?? animator.defaultPose
        let velocity = initialVelocity ?? physics.velocity
        animator.throwRotationOverride = max(-14,min(14,-Double(velocity.dx)/65))
        let mirror = selected.map { $0.allowMirroring && animator.facing == $0.nativeFacing } ?? false
        animator.showPose(selected,mirrored:mirror,crossfade:initialVelocity == nil)
        animator.setActivity(.throw)
        updateThrowBounds()
    }

    private func updateThrowBounds() {
        guard let frame = throwScreenFrame, let floor = throwFloorY else { return }
        let content = animator.throwCollisionEnvelope(in:panel.frame.size)
        throwBounds = PetScreenBounds(visibleFrame:frame,windowSize:panel.frame.size,visibleContent:content,margin:4).fixingFloor(at:floor)
        throwTransitionPending = animator.previousSprite != nil
        throwProfileChangeCount += 1
        if physics.isActive { physics.constrain(to:throwBounds!); move(to:physics.position) }
        #if DEBUG
        NSLog("[Nook throw-profile] change=%d pose=%@ tilt=%.3f rect=%@ originRange=%@ floor=%.3f transition=%@",throwProfileChangeCount,
            animator.currentPose?.id ?? "fallback",animator.throwRotationOverride ?? 0,String(describing:content),
            String(describing:throwBounds!.originRange),floor,String(throwTransitionPending))
        #endif
    }

    private func logThrowContacts(_ result: PetPhysics.StepResult) {
        #if DEBUG
        guard let frame = throwScreenFrame else { return }
        let content = animator.visibleRect(in:panel.frame.size,animated:true)
        if let point = result.wallContactPosition, let side = result.wallSide {
            let gap = side == .left ? point.x+content.minX-frame.minX : frame.maxX-(point.x+content.maxX)
            NSLog("[Nook throw-contact] edge=%@ gapPt=%.3f speed=%.3f pose=%@ tilt=%.3f contact=%@",side.rawValue,gap,
                result.wallImpactSpeed,animator.currentPose?.id ?? "fallback",animator.pose.rotation,String(describing:point))
        }
        if let point = result.ceilingContactPosition {
            NSLog("[Nook throw-contact] edge=top gapPt=%.3f pose=%@ tilt=%.3f contact=%@",frame.maxY-(point.y+content.maxY),
                animator.currentPose?.id ?? "fallback",animator.pose.rotation,String(describing:point))
        }
        #endif
    }

    private func advanceThrowPresentation(_ result: PetPhysics.StepResult, by dt: TimeInterval) {
        if throwPhase != result.phase { throwPhase = result.phase; logEvent("physicsPhase") }
        if lockedLandingPoseID != nil {
            if result.didLand { logEvent("repeatGroundContact impact=\(result.landingSpeed)") }
            if result.wallImpactSpeed > 0 { logEvent("groundWall impact=\(result.wallImpactSpeed)") }
            return
        }
        if abs(physics.velocity.dx) >= PetPhysics.stopSpeed {
            animator.setFacing(physics.velocity.dx < 0 ? .left : .right)
        }
        // First ground contact wins even if a wall collision occurs in this tick.
        if let impact = result.firstGroundImpact {
            throwLandingImpact = impact
            let strength = throwLandingPolicy.classify(impact)
            throwLandingStrength = strength
            let selected = strength == .heavy ? (pose(for: .fallen) ?? uprightLandingPose()) : uprightLandingPose()
            lockedLandingPoseID = selected?.id ?? "fallback"
            let mirror = selected.map { $0.allowMirroring && animator.facing != $0.nativeFacing } ?? false
            animator.throwRotationOverride = nil
            if strength == .light {
                let shown = showStationaryPose(selected)
                lockedLandingPoseID = shown?.id ?? "fallback"
            } else { animator.showPose(selected, mirrored: mirror) }
            animator.setActivity(.landing)
            updateThrowBounds()
            landingFeedbackCount += 1
            wallReactionRemaining = 0
            logEvent("firstGroundContact impact=\(impact.verticalSpeed) horizontal=\(impact.horizontalSpeed) dropHeight=\(impact.dropHeight) strength=\(strength.rawValue)")
            return
        }
        let wasReacting = wallReactionRemaining > 0
        wallReactionRemaining = max(0, wallReactionRemaining - dt)
        if result.wallImpactSpeed >= 350 && wallReactionRemaining <= 0 {
            animator.throwRotationOverride = max(-14,min(14,-Double(physics.velocity.dx)/65))
            let reactions = animator.availablePoses.filter { PetPoseQuery.surprised.matches($0) && $0.posture != .fallen }
            let index = WeightedSelection.index(weights: reactions.map(\.weight), unitRandom: randomUnit())
            animator.showPose(index.map { reactions[$0] } ?? animator.availablePoses.first { $0.id == throwFlightPoseID } ?? animator.defaultPose)
            animator.setActivity(.throw)
            updateThrowBounds()
            wallReactionRemaining = 0.35
            logEvent("airWallReaction")
        } else if (wasReacting && wallReactionRemaining <= 0) || (result.wallImpactSpeed > 0 && wallReactionRemaining <= 0) {
            showThrowFlight()
        } else if wallReactionRemaining <= 0, let current = animator.currentPose {
            animator.setMirrorOverride(current.allowMirroring && animator.facing == current.nativeFacing)
        }
    }

    private func uprightLandingPose() -> PetPose? {
        pose(for: .sit) ?? pose(for: .neutral) ?? animator.defaultPose
    }

    private func finishUserThrow() {
        throwPhase = .settled
        animator.throwRotationOverride = nil; throwTransitionPending = false
        let heavy = throwLandingStrength == .heavy
        var steps: [PetBehaviorStep]
        if heavy {
            let pool = animator.availablePoses.filter {
                throwRecoveryPoseIDs.contains($0.id) && $0.posture != .restrained &&
                    $0.primaryCategory != .sleep && $0.category != .sleep
            }
            let index = WeightedSelection.index(weights: pool.map(\.weight), unitRandom: randomUnit())
            let selected = index.map { pool[$0] } ?? pose(for: .landingRest) ?? uprightLandingPose()
            let rest: PetBehaviorStep.Action = selected.map { .poseID($0.id) } ?? .hold
            let upright: PetBehaviorStep.Action = uprightLandingPose().map { .poseID($0.id) } ?? .hold
            steps = [.init(action: rest, durationRange: PetBehaviorTiming.throwRest, effect: .subtleBreathing),
                     .init(action: upright, durationRange: 2...4, effect: .subtleBreathing)]
        } else {
            // Keep the same normal contact pose through settlement, without another image change.
            steps = [.init(action: .hold, durationRange: 0.4...0.8, effect: .subtleBreathing)]
        }
        throwRecoveryCount += 1
        isUserThrowRecovery = true
        let definition = PetBehaviorSequence(id: .recovery, weight: 0, cooldown: 2, minimumIdleTime: 0,
            allowedFromStates: PetPoseCategory.allCases, steps: steps)
        sequencePlayer.start(definition, trigger: .landing, unit: randomUnit())
        rhythm.record(definition)
        applySequenceStep()
        logEvent("settledRecovery strength=\(throwLandingStrength?.rawValue ?? "light") plannedRest=\(sequencePlayer.remaining)")
    }

    private func tracePoseChange() {
        let id = animator.currentPose?.id ?? "fallback"
        guard observedPoseID != id else { return }
        logEvent("poseChange previous=\(observedPoseID ?? "none") dwell=\(rhythm.time-poseChangedAt)")
        observedPoseID = id; poseChangedAt = rhythm.time
    }

    private func logEvent(_ event: String) {
        #if DEBUG
        NSLog("[Nook event] t=%.3f event=%@ trigger=%@ sequence=%@ step=%d pose=%@ phase=%@ pos=%@ velocity=%@ feedback=%d recovery=%d", rhythm.time, event,
              physicsSource == .userThrow ? "userThrow" :
                (isManualAction && !sequencePlayer.isActive ? "manualAction" : sequencePlayer.trigger.rawValue),
              activeSequenceID?.rawValue ?? "idle", sequencePlayer.index, animator.currentPose?.id ?? "fallback",
              throwPhase?.rawValue ?? "none", String(describing: panel.frame.origin), String(describing: physics.velocity), landingFeedbackCount, throwRecoveryCount)
        #endif
    }

    func startRecovery(impact: CGFloat, trigger: PetSequenceTrigger) {
        #if DEBUG
        NSLog("[Nook recovery] impact=\(impact) trigger=\(trigger.rawValue)")
        #endif
        cancelSequence()
        stopMotion()
        recoveryCooldown = PetLocomotion.recoveryDuration
        actionCategory = .idle
        var steps: [PetBehaviorStep]
        if impact >= 650 {
            steps = [.init(action: .pose(.fallen), durationRange: 0.7...1.3, activity: .landing),
                     .init(action: .pose(.landingRest), durationRange: 0.5...1, activity: .idle)]
        } else if impact >= 300 || trigger == .dragWake {
            steps = [.init(action: .pose(.landingRest), durationRange: 0.7...1.2, activity: .landing)]
        } else {
            steps = [.init(action: .hold, durationRange: 0.65...0.65, activity: .landing)]
        }
        if impact >= 300 || trigger == .dragWake {
            steps.append(.init(action: .pose(.sit), durationRange: 1...2, effect: .subtleBreathing))
        }
        let definition = PetBehaviorSequence(id: .recovery, weight: 0, cooldown: 2, minimumIdleTime: 0,
                                             allowedFromStates: PetPoseCategory.allCases, steps: steps)
        sequencePlayer.start(definition, trigger: trigger, unit: randomUnit())
        rhythm.record(definition)
        applySequenceStep()
    }

    private func beginImpulse(_ kind: PetImpulseKind) -> Bool {
        guard !isPaused && !pointer.isPressed && !physics.isActive else { return false }
        let origin = panel.frame.origin
        let bounds = currentBounds()
        let range = bounds.originRange
        var selected = pose(for: kind == .dive ? .dive : .hop)
        guard selected != nil else { return false }
        let drop: CGFloat = kind == .dive ? 60 : 30
        if kind == .dive && origin.y-range.minY < 40 { return false }
        if kind == .pounce && origin.y-range.minY < 30 {
            // A front-facing jump is the honest fallback for a same-height floor hop.
            selected = animator.availablePoses.first { $0.primaryCategory == .airborne && $0.locomotionType == .jump && $0.movementDirection == .any && $0.emotion == .neutral }
            guard selected != nil else { return false }
        }
        let leftRoom = origin.x-range.minX, rightRoom = range.maxX-origin.x
        let left = leftRoom >= 110 && (rightRoom < 110 || animator.facing == .left)
        if kind == .pounce && max(leftRoom,rightRoom) < 110 { return false }
        let floor = max(range.minY, origin.y-drop)
        impulseBounds = PetScreenBounds(visibleFrame: CGRect(x: range.minX,y:floor,width:range.width+panel.frame.width,
                                                            height:range.maxY+panel.frame.height-floor), windowSize:panel.frame.size)
        impulseOrigin = origin
        physicsSource = .specialImpulse
        impactSpeed = 0
        let dx: CGFloat = kind == .dive ? 0 : (left ? -180 : 180)
        let mirrored = selected.map { $0.allowMirroring && $0.movementDirection.unitVector.dx * dx < 0 } ?? false
        animator.showPose(selected, mirrored: mirrored)
        animator.effectOverride = PetProgrammaticEffect.none
        animator.setActivity(.throw)
        actionCategory = .special
        physics.launch(from: origin, velocity: CGVector(dx:dx,dy:kind == .dive ? -240 : 200))
        rhythm.moved()
        return true
    }

    private func logSequence(_ event: String) {
        #if DEBUG
        print("[Nook sequence] \(event) id=\(activeSequenceID?.rawValue ?? "none") step=\(sequencePlayer.index) generation=\(sequencePlayer.generation) trigger=\(sequencePlayer.trigger.rawValue) pose=\(animator.currentPose?.id ?? "fallback")")
        #endif
    }

    var pauseMenuTitle: String { isPaused ? "继续" : "暂停" }

    func togglePause() { setPaused(!isPaused) }

    func pointerCanceled() {
        let wasDragging = pointer.isDragging
        pointer.reset()
        pressedWhileAngry = false
        dragWallSide = nil
        if wasDragging {
            beginIdle(keepingPose: true)
            savePosition()
        }
    }

    func pointerDown(at point: CGPoint, time: TimeInterval) {
        let previousWall = wallClimb?.side
        pressedWhileAngry = isAngry
        wokeByDrag = actionCategory == .sleep || activeSequenceID == .sleep
        if wokeByDrag { rhythm.suppressSleep() }
        if activeSequenceID != .flee { cancelSequence(); stopMotion() }
        dragWallSide = previousWall
        pointer.begin(at: point, origin: panel.frame.origin, time: time)
    }

    func pointerDragged(at point: CGPoint, time: TimeInterval) {
        let wasDragging = pointer.isDragging
        pointer.update(at: point, time: time)
        guard pointer.isDragging else { return }
        if !wasDragging {
            let previousWall = dragWallSide
            cancelSequence(); stopMotion()
            dragWallSide = previousWall
            actionCategory = .idle; rhythm.moved(); animator.setActivity(.drag)
        }
        move(to: currentBounds(at: point).clamped(pointer.proposedOrigin(at: point)))
        dragWallSide = PetEdgePlacementPolicy.side(for:worldOutline(animated:true),in:screenFrame(at:point),retaining:dragWallSide)
    }

    func pointerUp(at point: CGPoint, time: TimeInterval) {
        pointerDragged(at: point, time: time)
        guard let release = pointer.end(at: point, time: time) else { return }
        #if DEBUG
        NSLog("[Nook input] release drag=\(release.wasDrag) speed=\(hypot(release.velocity.dx, release.velocity.dy)) paused=\(isPaused) wokeByDrag=\(wokeByDrag)")
        #endif
        if release.wasDrag {
            let speed = hypot(release.velocity.dx, release.velocity.dy)
            let dropOutline = worldOutline(animated:true)
            let dropFrame = screenFrame(at:point)
            let dropSide = PetEdgePlacementPolicy.side(for:dropOutline,in:dropFrame,retaining:dragWallSide)
            let cornerSide = PetEdgePlacementPolicy.bottomCornerSide(for:dropOutline,in:dropFrame,retaining:dragWallSide)
            if !isPaused && speed >= PetPhysics.throwThreshold {
                impactSpeed = 0
                throwRecoveryCount = 0; landingFeedbackCount = 0
                lockedLandingPoseID = nil; wallReactionRemaining = 0; throwPhase = .airborne
                physicsSource = .userThrow
                throwScreenFrame = (panel.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? .zero
                throwFloorY = throwScreenFrame!.minY-24+4
                throwFlightPoseID = (pose(for:.flight) ?? animator.defaultPose)?.id
                throwProfileChangeCount = 0
                isManualAction = false
                actionCategory = .idle
                if abs(release.velocity.dx) >= PetPhysics.stopSpeed {
                    animator.setFacing(release.velocity.dx < 0 ? .left : .right)
                }
                let speed = hypot(release.velocity.dx,release.velocity.dy)
                let factor = speed > PetPhysics.maximumSpeed ? PetPhysics.maximumSpeed/speed : 1
                let boundedVelocity = CGVector(dx:release.velocity.dx*factor,dy:release.velocity.dy*factor)
                showThrowFlight(initialVelocity:boundedVelocity)
                move(to:throwBounds!.clamped(panel.frame.origin))
                physics.launch(from:panel.frame.origin,velocity:release.velocity)
                logEvent("release")
            } else if speed < PetPhysics.throwThreshold, let side = cornerSide {
                beginCornerDrop(side:side)
                logEvent("cornerDrop side=\(side.rawValue) speed=\(speed) bottomGap=\(dropOutline.minY-dropFrame.minY)")
            } else if speed < PetPhysics.throwThreshold, let side = dropSide,
                      beginDropHang(side:side,outline:dropOutline) {
                logEvent("dropHang side=\(side.rawValue) speed=\(speed) gap=\(side == .left ? dropOutline.minX-screenFrame(at:point).minX : screenFrame(at:point).maxX-dropOutline.maxX)")
            } else {
                physics.stop(at: panel.frame.origin)
                recoveryCooldown = PetLocomotion.recoveryDuration
                startRecovery(impact: 0, trigger: wokeByDrag ? .dragWake : .drop)
            }
            dragWallSide = nil
            savePosition()
        } else {
            interact(at:point,angryAtPress:pressedWhileAngry)
        }
        pressedWhileAngry = false
    }

    func setPaused(_ value: Bool) {
        guard isPaused != value else { return }
        isPaused = value
        pausedReactionPose = nil
        if activeSequenceID == .flee {
            logEvent(value ? "pauseFlee" : "resumeFlee")
            if !value && sequencePlayer.index == 0 && !locomotion.isActive && wallClimb == nil { applySequenceStep() }
        } else if wallClimb != nil {
            logEvent(value ? "pauseClimb" : "resumeClimb")
        } else if throwPhase != nil {
            logEvent(value ? "pauseThrow" : "resumeThrow")
        } else if value {
            cancelSequence()
            stopMotion()
            animator.effectOverride = nil
            animator.setActivity(.idle)
        } else {
            if actionCategory == .sleep { startSequence(.wake, trigger: .naturalWake) }
            else { beginIdle() }
        }
        savePosition()
    }

    func resetPosition() {
        pointer.reset()
        recoveryCooldown = 0
        beginIdle()
        move(to: defaultOrigin())
        restingEdgeSide = nil; dragWallSide = nil
        savePosition()
    }

    private func submenuItem(_ title: String, _ build: (NSMenu) -> Void) -> NSMenuItem {
        let submenu = NSMenu(title: title)
        submenu.autoenablesItems = false
        build(submenu)
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        return item
    }

    func contextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        addMenuItem(pauseMenuTitle, action: #selector(pauseFromMenu), to: menu)
        addMenuItem("互动", action: #selector(interactionFromMenu), to: menu, enabled: !physics.isActive)
        addMenuItem("行走", action: #selector(walkFromMenu), to: menu, enabled: canStartLocomotion)
        addMenuItem("跑动", action: #selector(runFromMenu), to: menu, enabled: canStartLocomotion)
        menu.addItem(submenuItem("动作") { addActionItems(to: $0) })
        menu.addItem(submenuItem("进阶") { advanced in
            advanced.addItem(submenuItem("八向行走") { addDirectionItems(to: $0) })
            advanced.addItem(submenuItem("走到屏幕边缘") { addEdgeItems(to: $0) })
            advanced.addItem(submenuItem("爬墙") { addClimbItems(to: $0) })
            advanced.addItem(submenuItem("调试行为") { addDebugItems(to: $0) })
        })
        menu.addItem(.separator())
        addMenuItem("召回到主屏", action: #selector(resetFromMenu), to: menu)
        let quit = NSMenuItem(title: "退出 Nook", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        quit.target = NSApplication.shared
        menu.addItem(quit)
        return menu
    }

    private func canPreview(_ category: PetPoseCategory) -> Bool {
        !pointer.isPressed && !physics.isActive && (animator.activity != .interaction || category == .interaction)
    }

    private func addActionItems(to actions: NSMenu) {
        let categories = PetPoseCategory.allCases.filter { !animator.poses(in: $0).isEmpty }
        for category in categories {
            let item = NSMenuItem(title: category.title, action: #selector(poseFromMenu), keyEquivalent: "")
            item.target = self
            item.representedObject = category.rawValue
            item.isEnabled = canPreview(category)
            actions.addItem(item)
        }
        actions.addItem(.separator())
        actions.addItem(submenuItem("姿势预览") { preview in
            for category in categories {
                preview.addItem(submenuItem(category.title) { group in
                    for pose in animator.poses(in: category) {
                        let item = NSMenuItem(title: pose.displayName.isEmpty ? category.title : pose.displayName,
                                              action: #selector(exactPoseFromMenu), keyEquivalent: "")
                        item.target = self
                        item.representedObject = pose.id
                        item.isEnabled = canPreview(category)
                        group.addItem(item)
                    }
                })
            }
        })
    }

    private func addDirectionItems(to directions: NSMenu) {
        for direction in PetMovementDirection.compass {
            let item = NSMenuItem(title: direction.menuTitle, action: #selector(moveFromMenu), keyEquivalent: "")
            item.target = self
            item.representedObject = direction.rawValue
            item.isEnabled = canStartLocomotion &&
                PetLocomotion.directedTarget(from: panel.frame.origin, direction: direction,
                                            within: currentBounds(safeInset: PetLocomotion.safeInset)) != nil
            directions.addItem(item)
        }
    }

    private func addEdgeItems(to edges: NSMenu) {
        for (direction, title) in [(PetMovementDirection.left, "走到左边缘"), (.right, "走到右边缘"),
                                   (.up, "走到上边缘"), (.down, "走到底边缘")] {
            let item = NSMenuItem(title: title, action: #selector(edgeFromMenu), keyEquivalent: "")
            item.target = self
            item.representedObject = direction.rawValue
            item.isEnabled = canStartLocomotion &&
                PetLocomotion.directedTarget(from: panel.frame.origin, direction: direction, within: currentBounds()) != nil
            edges.addItem(item)
        }
    }

    private func addClimbItems(to climb: NSMenu) {
        let notice = NSMenuItem(title: "临时姿势，待补专用素材", action: nil, keyEquivalent: "")
        notice.isEnabled = false
        climb.addItem(notice)
        for side in PetWallSide.allCases {
            for upward in [true, false] {
                let item = NSMenuItem(title: side.title + (upward ? "向上爬" : "向下爬"),
                                      action: #selector(climbFromMenu), keyEquivalent: "")
                item.target = self
                item.representedObject = side.rawValue + (upward ? ":up" : ":down")
                item.isEnabled = canStartClimb
                climb.addItem(item)
            }
        }
        addMenuItem("结束爬墙", action: #selector(stopClimbFromMenu), to: climb, enabled: wallClimb != nil)
    }

    private func addDebugItems(to debug: NSMenu) {
        for id in [PetSequenceID.sit, .sleep, .wake, .angry, .pounce, .dive, .recovery, .back, .bored] {
            guard let sequence = sequences.first(where: { $0.id == id }), sequenceAvailable(sequence) else { continue }
            let item = NSMenuItem(title: id.title, action: #selector(sequenceFromMenu), keyEquivalent: "")
            item.target = self
            item.representedObject = id.rawValue
            item.isEnabled = !isPaused && !pointer.isPressed && !physics.isActive
            debug.addItem(item)
        }
        addMenuItem("随机行为", action: #selector(randomFromMenu), to: debug, enabled: !isPaused && !physics.isActive)
    }

    func showContextMenu(with event: NSEvent, in view: NSView) {
        pointerCanceled()
        isMenuOpen = true
        defer { isMenuOpen = false }
        NSMenu.popUpContextMenu(contextMenu(), with: event, for: view)
    }

    private func addMenuItem(_ title: String, action: Selector, to menu: NSMenu, enabled: Bool = true) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.isEnabled = enabled
        menu.addItem(item)
    }

    @objc private func pauseFromMenu(_ sender: NSMenuItem) { togglePause() }
    @objc private func poseFromMenu(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String, let category = PetPoseCategory(rawValue: name) else { return }
        previewPose(in: category)
    }
    @objc private func walkFromMenu(_ sender: NSMenuItem) { beginWalk(manual: true) }
    @objc private func runFromMenu(_ sender: NSMenuItem) { beginLocomotion(type: .run, manual: true) }
    @objc private func moveFromMenu(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String, let direction = PetMovementDirection(rawValue: name) else { return }
        beginLocomotion(direction: direction, manual: true)
    }
    @objc private func interactionFromMenu(_ sender: NSMenuItem) { interact() }
    @objc private func edgeFromMenu(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String,let direction = PetMovementDirection(rawValue:name) else { return }
        beginLocomotion(direction:direction,manual:true,toEdge:true)
    }
    @objc private func exactPoseFromMenu(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        previewPose(id:id)
    }
    @objc private func climbFromMenu(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String else { return }
        let parts = raw.split(separator:":")
        guard parts.count == 2,let side = PetWallSide(rawValue:String(parts[0])) else { return }
        beginWallClimb(side:side,upward:parts[1] == "up")
    }
    @objc private func stopClimbFromMenu(_ sender: NSMenuItem) { finishWallClimb(immediately:true) }
    @objc private func sequenceFromMenu(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let id = PetSequenceID(rawValue: raw) else { return }
        startSequence(id, trigger: .manual)
    }
    @objc private func randomFromMenu(_ sender: NSMenuItem) { beginIdle(); chooseAndStartSequence() }
    @objc private func resetFromMenu(_ sender: NSMenuItem) { resetPosition() }

    private func move(to origin: CGPoint) {
        // NSWindow may align displayed coordinates to pixels; retain subpixel movement.
        logicalOrigin = origin
        guard origin != panel.frame.origin else { return }
        panel.setFrameOrigin(origin)
        positionDirty = true
    }

    func savePosition() {
        positionStore.save(origin: panel.frame.origin, isPaused: isPaused)
        positionDirty = false
        saveElapsed = 0
    }

    private func currentBounds(at point: CGPoint? = nil, safeInset: CGFloat = 0) -> PetScreenBounds {
        if physicsSource == .userThrow, let throwBounds { return throwBounds }
        var content = animator.visibleRect(in:panel.frame.size,animated:pointer.isDragging)
        if (activeSequenceID == .flee || stationaryTransitionPending), let previous = animator.previousSprite {
            content = content.union(animator.visibleRect(in:panel.frame.size,sprite:previous,animated:pointer.isDragging))
        }
        return visualBounds(content:content,at:point,margin:max(4,safeInset))
    }

    private func visualBounds(content: CGRect, at point: CGPoint? = nil, margin: CGFloat = 4) -> PetScreenBounds {
        PetScreenBounds(visibleFrame:screenFrame(at:point),windowSize:panel.frame.size,visibleContent:content,margin:margin)
    }

    private func boundsForPose(_ pose: PetPose?, mirrored: Bool) -> PetScreenBounds {
        var sprite = animator.sprite(for:pose); sprite.mirrorOverride = mirrored
        return visualBounds(content:animator.visibleRect(in:panel.frame.size,sprite:sprite,wallRotation:0))
    }

    // The first screen is the primary one (with the menu bar): recall always returns there.
    private func defaultOrigin() -> CGPoint {
        let frame = NSScreen.screens.first?.visibleFrame ?? .zero
        let bounds = PetScreenBounds(visibleFrame: frame, windowSize: panel.frame.size,
                                     visibleContent: animator.visibleRect(in: panel.frame.size), margin: 4)
        return bounds.clamped(CGPoint(x: bounds.originRange.maxX - 48, y: bounds.originRange.minY + 48))
    }

    @objc private func screenParametersChanged(_ notification: Notification) {
        pointerCanceled()
        move(to: currentBounds().clamped(panel.frame.origin))
        cancelSequence()
        stopMotion()
        beginIdle()
        if animator.activity == .throw || animator.activity == .walk { animator.setActivity(.idle) }
        savePosition()
    }
}

@MainActor
private final class PetPanel: NSPanel {
    // AppKit's whole-window top constraint conflicts with transparent-margin overflow.
    // The controller always clamps the visible character and keeps panel overlap instead.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

@MainActor
private final class PetHostingView: NSHostingView<PetView> {
    weak var controller: PetWindowController?

    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) {
            rightMouseDown(with: event)
        } else {
            controller?.pointerDown(at: screenLocation(event), time: event.timestamp)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        controller?.pointerDragged(at: screenLocation(event), time: event.timestamp)
    }

    override func mouseUp(with event: NSEvent) {
        controller?.pointerUp(at: screenLocation(event), time: event.timestamp)
    }

    override func rightMouseDown(with event: NSEvent) {
        controller?.showContextMenu(with: event, in: self)
    }

    private func screenLocation(_ event: NSEvent) -> CGPoint {
        window?.convertPoint(toScreen: event.locationInWindow) ?? event.locationInWindow
    }
}
