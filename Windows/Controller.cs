using System;
using System.Collections.Generic;
using System.Linq;

namespace Nook
{
    sealed class PetWindowController
    {
        internal static readonly CGSize Size = new CGSize(180, 180);
        internal readonly PetAnimator animator;
        private readonly IPetDesktop desktop;
        private readonly PetPositionStore positionStore;
        private readonly Func<double> randomUnit;
        private readonly string[] throwRecoveryPoseIDs;
        private readonly string wallClimbPoseID;
        private readonly PetBehaviorOption[] behaviorOptions;
        private readonly PetBehaviorSequence[] sequences;
        private readonly PetThrowLandingPolicy throwLandingPolicy;
        private readonly PetPointerTracker pointer = new PetPointerTracker();

        internal bool isPaused { get; private set; }
        internal readonly PetPhysics physics = new PetPhysics();
        internal PetLocomotion locomotion { get; private set; }
        internal readonly PetSequencePlayer sequencePlayer = new PetSequencePlayer();
        internal readonly PetBehaviorRhythm rhythm = new PetBehaviorRhythm();
        internal PetPoseCategory actionCategory { get; private set; }
        internal bool isManualAction { get; private set; }
        internal double poseDwellRemaining { get; private set; }
        internal double recoveryCooldown { get; private set; }
        internal PetLocomotionMatch? locomotionMatch { get; private set; }
        internal PetWallClimb wallClimb { get; private set; }
        internal PetWallSide? restingEdgeSide { get; private set; }
        internal PetPhysics.MotionPhase? throwPhase { get; private set; }
        internal PetThrowLandingStrength? throwLandingStrength { get; private set; }
        internal PetPhysics.LandingImpact? throwLandingImpact { get; private set; }
        internal string lockedLandingPoseID { get; private set; }
        internal int throwRecoveryCount { get; private set; }
        internal int landingFeedbackCount { get; private set; }
        internal PetScreenBounds? throwBounds { get; private set; }
        internal int throwProfileChangeCount { get; private set; }
        internal enum PhysicsSource { userThrow, specialImpulse }
        internal PhysicsSource? physicsSource { get; private set; }

        private double behaviorRemaining;
        private PetScreenBounds? impulseBounds;
        private CGPoint? impulseOrigin;
        private double wallReactionRemaining;
        private PetWallSide? dragWallSide;
        private bool stationaryTransitionPending;
        private double lastClimbTime = double.NegativeInfinity;
        private CGRect? throwScreenFrame;
        private double throwFloorY;
        private string throwFlightPoseID;
        private bool throwTransitionPending;
        private bool wokeByDrag;
        private bool pressedWhileAngry;
        private CGPoint? fleeClickPoint;
        private PetPose pausedReactionPose;
        private PetPoseCategory pausedReactionCategory;
        private bool isMenuOpen;
        private bool positionDirty;
        private double saveElapsed;

        internal CGPoint origin { get; private set; }
        internal PetSequenceID? activeSequenceID { get { return sequencePlayer.sequence == null ? (PetSequenceID?)null : sequencePlayer.sequence.id; } }
        private bool isFeedback { get { return animator.activity == PetActivity.interaction || animator.activity == PetActivity.landing; } }
        private double feedbackDuration { get { return animator.activity == PetActivity.interaction ? 0.8 : 0.65; } }
        private bool isClickSequence { get { return sequencePlayer.isActive && sequencePlayer.trigger == PetSequenceTrigger.click; } }
        private bool frozenThrow { get { return isPaused && (throwPhase.HasValue || wallClimb != null || activeSequenceID == PetSequenceID.flee) && !pointer.isDragging; } }
        internal bool needsTick
        {
            get { return !isPaused || pointer.isPressed || positionDirty ||
                (!frozenThrow && (isClickSequence || animator.previousSprite.HasValue ||
                    (isFeedback && (!sequencePlayer.isActive || animator.activityElapsed < feedbackDuration)))); }
        }

        internal PetWindowController(PetCharacter character, IPetDesktop desktop,
            PetPositionStore positionStore = null, Func<double> randomUnit = null,
            PetThrowLandingPolicy throwLandingPolicy = null)
        {
            this.desktop = desktop;
            this.positionStore = positionStore ?? new PetPositionStore();
            this.randomUnit = randomUnit ?? new Random().NextDouble;
            this.throwLandingPolicy = throwLandingPolicy ?? new PetThrowLandingPolicy();
            throwRecoveryPoseIDs = character.throwRecoveryPoseIDs.ToArray();
            wallClimbPoseID = character.wallClimbPoseID;
            behaviorOptions = character.behaviorOptions.ToArray();
            sequences = character.behaviorSequences.ToArray();
            animator = new PetAnimator(character);
            locomotion = new PetLocomotion();
            actionCategory = PetPoseCategory.idle;
            isPaused = this.positionStore.isPaused;
            origin = this.positionStore.restoredOrigin(desktop.VisibleFrames, Size, animator.visibleRect(Size)) ?? defaultOrigin();
            desktop.MoveTo(origin);
            poseDwellRemaining = PetBehaviorTiming.dwell(animator.currentPose, this.randomUnit());
            behaviorRemaining = PetBehaviorTiming.sample(PetBehaviorTiming.decisionGap, this.randomUnit());
            physics.stop(origin);
        }

        internal void show() { desktop.Show(); }

        internal void shutdown()
        {
            cancelSequence();
            savePosition();
            desktop.Hide();
        }

        internal void advance(double elapsed)
        {
            if (!Geometry.isFinite(elapsed) || elapsed <= 0 || isMenuOpen) return;
            var dt = Math.Min(1.0 / 15, elapsed);
            var quiet = !isPaused && !pointer.isPressed && !physics.isActive && !locomotion.isActive &&
                (actionCategory == PetPoseCategory.idle || actionCategory == PetPoseCategory.sit || actionCategory == PetPoseCategory.lie) &&
                animator.activity == PetActivity.idle;
            rhythm.advance(dt, quiet);
            if (!isPaused && !pointer.isPressed)
            {
                recoveryCooldown = Math.Max(0, recoveryCooldown - dt);
                if (wallClimb != null && wallClimb.phase != PetWallClimb.Phase.approaching) advanceWallClimb(dt);
                else if (physics.isActive) advancePhysics(dt);
                else if (locomotion.isActive) advanceLocomotion(dt);
                else if (sequencePlayer.isActive) advanceSequence(dt);
                else if (isFeedback)
                {
                    if (animator.activityElapsed >= feedbackDuration) beginIdle();
                }
                else
                {
                    behaviorRemaining -= dt;
                    if (!isManualAction && actionCategory == PetPoseCategory.idle)
                        poseDwellRemaining = Math.Max(0, poseDwellRemaining - dt);
                    if (behaviorRemaining <= 0 && (isManualAction || actionCategory != PetPoseCategory.idle || poseDwellRemaining <= 0))
                    {
                        if (actionCategory == PetPoseCategory.sleep) startSequence(PetSequenceID.wake, PetSequenceTrigger.naturalWake);
                        else if (isManualAction || actionCategory != PetPoseCategory.idle) beginIdle();
                        else chooseAndStartSequence();
                    }
                }
            }
            else if (!pointer.isPressed && isClickSequence && activeSequenceID != PetSequenceID.flee)
                advanceSequence(dt);
            else if (!pointer.isPressed && !sequencePlayer.isActive && !physics.isActive && !throwPhase.HasValue &&
                isFeedback && animator.activityElapsed >= feedbackDuration)
                beginIdle();

            var manualFeedback = isClickSequence || pointer.isDragging || isFeedback;
            if (!frozenThrow && (!isPaused || manualFeedback || animator.previousSprite.HasValue))
            {
                var velocity = pointer.isDragging ? pointer.velocity : (physics.isActive ? physics.velocity : locomotion.velocity);
                animator.advance(dt, velocity, animate: !isPaused || manualFeedback);
            }
            if (physicsSource == PhysicsSource.userThrow && throwTransitionPending && !animator.previousSprite.HasValue)
                updateThrowBounds();
            if (stationaryTransitionPending && !animator.previousSprite.HasValue) stationaryTransitionPending = false;
            if (!physics.isActive && !locomotion.isActive && wallClimb == null && !throwPhase.HasValue && !pointer.isPressed)
                move(currentBounds().clamped(origin));

            saveElapsed += dt;
            if (positionDirty && saveElapsed >= 2) savePosition();
        }

        internal void advancePausedClock(double elapsed)
        {
            if (isPaused && !isMenuOpen) rhythm.advance(elapsed, quiet: false);
        }

        private void advancePhysics(double dt)
        {
            var source = physicsSource;
            var result = physics.advance(dt, impulseBounds ?? currentBounds());
            move(physics.position);
            if (source == PhysicsSource.userThrow) advanceThrowPresentation(result, dt);
            else if (source == PhysicsSource.specialImpulse && (result.didLand ||
                (impulseOrigin.HasValue && Math.Abs(physics.position.x - impulseOrigin.Value.x) >= 120)))
                physics.stop(physics.position);
            if (physics.isActive) return;

            physicsSource = null;
            impulseBounds = null;
            impulseOrigin = null;
            recoveryCooldown = PetLocomotion.recoveryDuration;
            if (source == PhysicsSource.specialImpulse) nextSequenceStep();
            else finishUserThrow();
            savePosition();
        }

        private void advanceLocomotion(double dt)
        {
            var oldDirection = locomotion.direction;
            var ended = locomotion.advance(dt, currentBounds());
            move(locomotion.position);
            if (ended)
            {
                rhythm.moved();
                if (wallClimb != null && wallClimb.phase == PetWallClimb.Phase.approaching) attachToWall();
                else if (!tryFleeWallClimb() && !tryAutomaticWallClimb())
                {
                    if (sequencePlayer.isActive) nextSequenceStep();
                    else startArrival(locomotion.type);
                }
            }
            else if (oldDirection != locomotion.direction)
            {
                var match = PetLocomotionPoseSelector.select(animator.availablePoses, animator.defaultPose,
                    locomotion.type, locomotion.direction, randomUnit());
                locomotionMatch = match;
                applyLocomotionMatch(match);
            }
        }

        private void stopMotion()
        {
            physics.stop(origin);
            physicsSource = null;
            impulseBounds = null;
            impulseOrigin = null;
            throwPhase = null;
            lockedLandingPoseID = null;
            wallReactionRemaining = 0;
            throwLandingStrength = null;
            throwLandingImpact = null;
            throwBounds = null;
            throwScreenFrame = null;
            throwFlightPoseID = null;
            throwTransitionPending = false;
            animator.throwRotationOverride = null;
            if (wallClimb != null) restingEdgeSide = wallClimb.side;
            wallClimb = null;
            animator.wallRotation = 0;
            dragWallSide = null;
            stationaryTransitionPending = false;
            locomotion.stop(origin);
            locomotionMatch = null;
        }

        internal void beginIdle(bool keepingPose = false)
        {
            cancelSequence();
            stopMotion();
            actionCategory = PetPoseCategory.idle;
            isManualAction = false;
            var current = animator.currentPose;
            var canKeep = current != null &&
                (current.category == PetPoseCategory.idle || current.category == PetPoseCategory.sit || current.category == PetPoseCategory.lie) &&
                (current.primaryCategory == PetPosePrimaryCategory.neutral || current.primaryCategory == PetPosePrimaryCategory.rest ||
                 current.primaryCategory == PetPosePrimaryCategory.orientation) &&
                current.posture != PetPosture.restrained && current.emotion != PetEmotion.sleepy;
            var next = keepingPose && canKeep ? current :
                animator.choosePose(new[] { PetPoseCategory.idle }, current == null ? null : current.id, randomUnit()) ?? animator.defaultPose;
            var shown = showStationaryPose(next);
            animator.setActivity(PetActivity.idle);
            poseDwellRemaining = PetBehaviorTiming.dwell(shown, randomUnit());
            behaviorRemaining = PetBehaviorTiming.sample(PetBehaviorTiming.decisionGap, randomUnit());
            if (positionDirty) savePosition();
        }

        internal void beginWalk(bool manual = false) { beginLocomotion(manual: manual); }

        private bool canStartLocomotion
        {
            get { return !isPaused && !pointer.isPressed && !physics.isActive && wallClimb == null && recoveryCooldown <= 0 &&
                !isFeedback && actionCategory != PetPoseCategory.sleep && actionCategory != PetPoseCategory.lie &&
                actionCategory != PetPoseCategory.sit; }
        }

        internal bool beginLocomotion(PetLocomotionType type = PetLocomotionType.walk, PetMovementDirection? direction = null,
            bool manual = false, double? speedUnit = null, bool fromSequence = false, bool toEdge = false, PetPose[] posePool = null)
        {
            if (!canStartLocomotion || (type != PetLocomotionType.walk && type != PetLocomotionType.run) ||
                (!manual && (actionCategory != PetPoseCategory.idle || isManualAction))) return false;

            var unit = speedUnit ?? randomUnit();
            var speeds = PetLocomotion.speedRange(type);
            var provisionalSpeed = PetBehaviorTiming.sample(speeds, unit);
            var duration = type == PetLocomotionType.walk ? PetBehaviorTiming.sample(PetLocomotion.walkDuration, randomUnit()) : 5;
            var bounds = currentBounds();
            var distance = toEdge ? Math.Max(bounds.originRange.width, bounds.originRange.height) * 2 : provisionalSpeed * duration;
            var roughTarget = direction.HasValue ? PetLocomotion.directedTarget(origin, direction.Value, distance, bounds) :
                PetLocomotion.nearbyTarget(origin, bounds, Math.Max(PetLocomotion.minimumDistance, distance), randomUnit);
            if (!roughTarget.HasValue) return false;
            var dx = roughTarget.Value.x - origin.x;
            var dy = roughTarget.Value.y - origin.y;
            var resolved = PetMovementDirections.resolved(new CGVector(dx, dy));
            var match = PetLocomotionPoseSelector.select(posePool ?? animator.availablePoses, animator.defaultPose, type, resolved, randomUnit());
            var speed = provisionalSpeed;
            var preferred = match.pose == null ? (Range?)null : match.pose.preferredSpeedRange;
            if (preferred.HasValue && Geometry.isFinite(preferred.Value.min) && Geometry.isFinite(preferred.Value.max) && preferred.Value.min > 0)
                speed = Math.Min(speeds.max, Math.Max(speeds.min, PetBehaviorTiming.sample(preferred.Value, unit)));
            var travelBounds = boundsForPose(match.pose, match.mirrored);
            var length = Geometry.hypot(dx, dy);
            var desired = toEdge ? Math.Max(travelBounds.originRange.width, travelBounds.originRange.height) * 2 : speed * duration;
            var target = travelBounds.clamped(new CGPoint(origin.x + dx / length * desired, origin.y + dy / length * desired));
            var travelOrigin = travelBounds.clamped(origin);
            var plan = new PetLocomotion();
            var limit = toEdge ? Geometry.hypot(target.x - origin.x, target.y - origin.y) / speed + 0.2 :
                (type == PetLocomotionType.walk ? PetLocomotion.maximumDuration : 5);
            if (!plan.start(travelOrigin, target, speed, type, travelBounds, limit)) return false;
            if (!fromSequence) cancelSequence();
            stopMotion();
            rhythm.moved();
            actionCategory = PetPoseCategory.move;
            isManualAction = manual;
            locomotion = plan;
            locomotionMatch = match;
            behaviorRemaining = limit;
            applyLocomotionMatch(match);
            animator.setActivity(PetActivity.walk);
            move(travelOrigin);
            return true;
        }

        private void applyLocomotionMatch(PetLocomotionMatch match)
        {
            if (Math.Abs(locomotion.velocity.dx) > 0.001)
                animator.setFacing(locomotion.velocity.dx < 0 ? PetFacing.left : PetFacing.right);
            animator.showPose(match.pose, mirrored: match.pose == null ? (bool?)null : match.mirrored);
        }

        private PetPose climbPose
        {
            get { return animator.availablePoses.FirstOrDefault(p => p.id == wallClimbPoseID && p.isFullBody && p.posture != PetPosture.restrained); }
        }

        private bool canStartClimb
        {
            get { return climbPose != null && !isPaused && !pointer.isPressed && !physics.isActive &&
                actionCategory != PetPoseCategory.sleep && animator.activity != PetActivity.interaction; }
        }

        internal bool beginWallClimb(PetWallSide side, bool upward, bool manual = true)
        {
            if (!canStartClimb) return false;
            cancelSequence();
            stopMotion();
            actionCategory = PetPoseCategory.idle;
            isManualAction = false;
            var range = currentBounds().originRange;
            var edgeX = side == PetWallSide.left ? range.minX : range.maxX;
            var needsApproach = Math.Abs(origin.x - edgeX) > 40;
            if (needsApproach && !beginLocomotion(direction: side == PetWallSide.left ? PetMovementDirection.left : PetMovementDirection.right,
                manual: true, toEdge: true)) return false;
            wallClimb = new PetWallClimb(side, upward);
            isManualAction = manual;
            actionCategory = PetPoseCategory.move;
            lastClimbTime = rhythm.time;
            if (!needsApproach) attachToWall();
            return wallClimb != null;
        }

        private CGRect worldOutline(bool animated = false)
        {
            return animator.visibleRect(Size, animated: animated).offsetBy(origin.x, origin.y);
        }

        private CGRect screenFrame(CGPoint? point = null)
        {
            return desktop.ScreenFrame(point ?? new CGPoint(origin.x + Size.width / 2, origin.y + Size.height / 2));
        }

        private bool beginDropHang(PetWallSide side, CGRect outline)
        {
            var selected = climbPose;
            if (selected == null) return false;
            cancelSequence();
            stopMotion();
            restingEdgeSide = side;
            wallClimb = new PetWallClimb(side, true, isPlaced: true, phase: PetWallClimb.Phase.holding,
                remaining: PetBehaviorTiming.sample(PetEdgePlacementPolicy.hangDuration, randomUnit()));
            actionCategory = PetPoseCategory.special;
            isManualAction = false;
            // The unmounted image should not rotate into the wall mount.
            animator.showPose(selected, mirrored: side == PetWallSide.right, crossfade: false);
            animator.wallRotation = side == PetWallSide.left ? 90 : -90;
            animator.effectOverride = PetProgrammaticEffect.none;
            animator.setActivity(PetActivity.idle);
            var bounds = currentBounds();
            var content = animator.visibleRect(Size);
            var x = side == PetWallSide.left ? bounds.originRange.minX : bounds.originRange.maxX;
            move(bounds.clamped(new CGPoint(x, outline.midY - content.midY)));
            lastClimbTime = rhythm.time;
            return true;
        }

        private void beginCornerDrop(PetWallSide side)
        {
            cancelSequence();
            stopMotion();
            restingEdgeSide = side;
            recoveryCooldown = PetLocomotion.recoveryDuration;
            var selected = uprightLandingPose();
            startRecoverySteps(wokeByDrag ? PetSequenceTrigger.dragWake : PetSequenceTrigger.drop,
                new PetBehaviorStep(PetBehaviorAction.poseID, new Range(0.65, 0.65))
                { activity = PetActivity.landing, poseID = selected == null ? "" : selected.id });
        }

        private PetPose showStationaryPose(PetPose requested, double transition = 0.12)
        {
            var selected = requested ?? animator.defaultPose;
            if (selected == null || !selected.isFullBody || selected.posture != PetPosture.sitting ||
                (selected.primaryCategory != PetPosePrimaryCategory.neutral && selected.primaryCategory != PetPosePrimaryCategory.rest))
            {
                animator.showPose(selected, transition: transition);
                return selected;
            }
            restingEdgeSide = PetEdgePlacementPolicy.side(worldOutline(), screenFrame(), restingEdgeSide);
            if (!restingEdgeSide.HasValue)
            {
                animator.showPose(selected, transition: transition);
                return selected;
            }
            var inward = restingEdgeSide == PetWallSide.left ? PetFacing.right : PetFacing.left;
            if (!selected.allowMirroring && selected.nativeFacing != inward)
            {
                var alternatives = animator.availablePoses.Where(p => p.isFullBody && p.posture == PetPosture.sitting &&
                    (p.primaryCategory == PetPosePrimaryCategory.neutral || p.primaryCategory == PetPosePrimaryCategory.rest) &&
                    (p.allowMirroring || p.nativeFacing == inward)).ToArray();
                var index = WeightedSelection.index(alternatives.Select(p => p.weight), randomUnit());
                if (!index.HasValue)
                {
                    animator.showPose(selected, transition: transition);
                    return selected;
                }
                selected = alternatives[index.Value];
            }
            animator.setMirrorOverride(animator.mirrorScale < 0);
            animator.setFacing(inward);
            animator.showPose(selected, transition: transition, mirrored: selected.nativeFacing != inward);
            stationaryTransitionPending = animator.previousSprite.HasValue;
            if (!physics.isActive) move(currentBounds().clamped(origin));
            return selected;
        }

        private PetWallSide? sideAtWall()
        {
            var range = currentBounds().originRange;
            if (Math.Abs(origin.x - range.minX) <= 2) return PetWallSide.left;
            if (Math.Abs(origin.x - range.maxX) <= 2) return PetWallSide.right;
            return null;
        }

        private bool tryFleeWallClimb()
        {
            if (activeSequenceID != PetSequenceID.flee || sequencePlayer.index != 0 || fleePose == null) return false;
            var side = sideAtWall();
            if (!side.HasValue) return false;
            // The climb continues the same click sequence and cancellation token.
            wallClimb = new PetWallClimb(side.Value, randomUnit() < 0.5, isCrying: true);
            lastClimbTime = rhythm.time;
            attachToWall();
            return true;
        }

        private bool tryAutomaticWallClimb()
        {
            if (locomotion.type != PetLocomotionType.walk || isManualAction || climbPose == null ||
                rhythm.time - lastClimbTime < PetWallClimb.cooldown) return false;
            var side = sideAtWall();
            return side.HasValue && randomUnit() < PetWallClimb.automaticChance &&
                beginWallClimb(side.Value, randomUnit() < 0.5, manual: false);
        }

        private void attachToWall()
        {
            var climb = wallClimb;
            var selected = climb == null ? null : (climb.isCrying ? fleePose : climbPose);
            if (selected == null) { finishWallClimb(); return; }
            locomotion.stop(origin);
            var facing = climb.side == PetWallSide.left ? PetFacing.left : PetFacing.right;
            animator.showPose(selected, mirrored: climb.isCrying ? selected.nativeFacing != facing : climb.side == PetWallSide.right);
            animator.wallRotation = (climb.upward ? 90 : -90) * (climb.side == PetWallSide.left ? 1 : -1);
            animator.effectOverride = PetProgrammaticEffect.none;
            animator.setActivity(PetActivity.idle);
            var bounds = currentBounds();
            if (!climb.attach(bounds.clamped(origin), bounds, randomUnit())) { finishWallClimb(); return; }
            animator.wallRotation = (climb.upward ? 90 : -90) * (climb.side == PetWallSide.left ? 1 : -1);
            bounds = currentBounds();
            move(bounds.clamped(new CGPoint(climb.side == PetWallSide.left ? bounds.originRange.minX : bounds.originRange.maxX, origin.y)));
        }

        private void advanceWallClimb(double dt)
        {
            var climb = wallClimb;
            if (climb.phase == PetWallClimb.Phase.holding)
            {
                climb.remaining -= dt;
                if (climb.remaining <= 0) finishWallClimb();
                return;
            }
            var next = climb.advance(origin, dt, currentBounds());
            move(next.Item1);
            if (next.Item2) finishWallClimb();
        }

        internal void finishWallClimb(bool immediately = false)
        {
            var climb = wallClimb;
            if (climb != null && climb.isCrying)
            {
                if (climb.phase == PetWallClimb.Phase.climbing && !immediately)
                {
                    climb.phase = PetWallClimb.Phase.holding;
                    climb.remaining = PetBehaviorTiming.sample(new Range(3, 7), randomUnit());
                    var selected = climbPose;
                    if (selected != null) animator.showPose(selected, mirrored: climb.side == PetWallSide.right);
                    animator.effectOverride = PetProgrammaticEffect.none;
                    animator.setActivity(PetActivity.idle);
                    var bounds = currentBounds();
                    move(bounds.clamped(new CGPoint(climb.side == PetWallSide.left ? bounds.originRange.minX : bounds.originRange.maxX, origin.y)));
                    return;
                }
                wallClimb = null;
                animator.wallRotation = 0;
                locomotion.stop(origin);
                lastClimbTime = rhythm.time;
                nextSequenceStep();
                animator.setActivity(PetActivity.idle);
                animator.effectOverride = PetProgrammaticEffect.none;
                move(currentBounds().clamped(origin));
                return;
            }
            if (climb != null) restingEdgeSide = climb.side;
            lastClimbTime = rhythm.time;
            beginIdle();
            startSequence(PetSequenceID.sit, PetSequenceTrigger.arrival);
        }

        internal void previewPose(string id)
        {
            if (pointer.isPressed || physics.isActive) return;
            var selected = animator.availablePoses.FirstOrDefault(p => p.id == id);
            if (selected == null) return;
            setPreview(selected, selected.category, true);
        }

        internal void previewPose(PetPoseCategory category, bool manual = true)
        {
            if (pointer.isPressed || physics.isActive ||
                (animator.activity == PetActivity.interaction && category != PetPoseCategory.interaction)) return;
            if (category == PetPoseCategory.interaction) { interact(); return; }
            var selected = animator.choosePose(new[] { category }, animator.currentPose == null ? null : animator.currentPose.id, randomUnit());
            if (selected == null) return;
            if (category == PetPoseCategory.move && !isPaused) { beginWalk(manual); return; }
            setPreview(selected, category, manual);
        }

        private void setPreview(PetPose selected, PetPoseCategory category, bool manual)
        {
            cancelSequence();
            stopMotion();
            actionCategory = category;
            isManualAction = manual;
            behaviorRemaining = PetBehaviorTiming.dwell(selected, randomUnit());
            showStationaryPose(selected);
            animator.setActivity(PetActivity.idle);
        }

        private bool isAngry
        {
            get { var current = animator.currentPose;
                return activeSequenceID == PetSequenceID.angry || (current != null &&
                    current.primaryCategory == PetPosePrimaryCategory.emotion && current.emotion == PetEmotion.angry); }
        }

        private PetPose fleePose
        {
            get { return animator.availablePoses.FirstOrDefault(p => p.primaryCategory == PetPosePrimaryCategory.locomotion &&
                p.locomotionType == PetLocomotionType.run && p.emotion == PetEmotion.sad && p.isFullBody); }
        }

        internal void interact(CGPoint? point = null, bool angryAtPress = false)
        {
            if (pointer.isPressed || physics.isActive || activeSequenceID == PetSequenceID.flee) return;
            if ((angryAtPress || isAngry) && fleePose != null)
            {
                startSequence(PetSequenceID.flee, PetSequenceTrigger.click, interactionPoint: point);
                return;
            }
            if (isPaused && pausedReactionPose == null)
            {
                pausedReactionPose = animator.currentPose;
                pausedReactionCategory = actionCategory;
            }
            var sleeping = actionCategory == PetPoseCategory.sleep;
            if (sleeping) pausedReactionPose = null;
            var reaction = rhythm.clicked();
            if (sleeping) rhythm.suppressSleep();
            startSequence(sleeping ? PetSequenceID.clickWake : reaction, PetSequenceTrigger.click);
        }

        private bool beginFleeMovement()
        {
            var selected = fleePose;
            if (selected == null) return false;
            var visibleCenter = origin.x + animator.visibleRect(Size).midX;
            var left = boundsForPose(selected, selected.nativeFacing != PetFacing.left);
            var right = boundsForPose(selected, selected.nativeFacing != PetFacing.right);
            var leftRoom = Math.Max(0, origin.x - left.originRange.minX);
            var rightRoom = Math.Max(0, right.originRange.maxX - origin.x);
            var clickX = fleeClickPoint.HasValue ? fleeClickPoint.Value.x : visibleCenter;
            bool goLeft = Math.Abs(clickX - visibleCenter) < 1 ? leftRoom >= rightRoom : clickX >= visibleCenter;
            var preferredRoom = goLeft ? leftRoom : rightRoom;
            var alternateRoom = goLeft ? rightRoom : leftRoom;
            if (preferredRoom < 80 && alternateRoom > preferredRoom) goLeft = !goLeft;
            recoveryCooldown = 0;
            animator.setActivity(PetActivity.idle);
            return beginLocomotion(PetLocomotionType.run, goLeft ? PetMovementDirection.left : PetMovementDirection.right,
                fromSequence: true, posePool: new[] { selected });
        }

        internal PetBehavior chooseAutomaticBehavior(double? unitRandom = null)
        {
            var options = behaviorOptions.Where(option =>
            {
                switch (option.behavior)
                {
                    case PetBehavior.sit: return animator.poses(PetPoseCategory.sit).Length != 0;
                    case PetBehavior.lie: return animator.poses(PetPoseCategory.lie).Length != 0;
                    case PetBehavior.sleep: return animator.poses(PetPoseCategory.sleep).Length != 0;
                    case PetBehavior.special:
                        return animator.availablePoses.Any(p => p.category == PetPoseCategory.special || p.category == PetPoseCategory.angry);
                    default: return true;
                }
            }).ToArray();
            var index = WeightedSelection.index(options.Select(o => o.weight), unitRandom ?? randomUnit());
            return index.HasValue ? options[index.Value].behavior : PetBehavior.idle;
        }

        internal void beginBehavior(PetBehavior value)
        {
            if (isPaused || pointer.isPressed || physics.isActive || actionCategory != PetPoseCategory.idle || isManualAction) return;
            switch (value)
            {
                case PetBehavior.turn: startSequence(PetSequenceID.back, PetSequenceTrigger.automatic); break;
                case PetBehavior.walk: startSequence(PetSequenceID.walk, PetSequenceTrigger.automatic); break;
                case PetBehavior.sit: startSequence(PetSequenceID.sit, PetSequenceTrigger.automatic); break;
                case PetBehavior.lie: startSequence(PetSequenceID.lie, PetSequenceTrigger.automatic); break;
                case PetBehavior.sleep: startSequence(PetSequenceID.sleep, PetSequenceTrigger.automatic); break;
                case PetBehavior.special: startSequence(PetSequenceID.look, PetSequenceTrigger.automatic); break;
                default: beginIdle(); break;
            }
        }

        private PetPose choosePose(PetPoseQuery query)
        {
            var current = animator.currentPose;
            var pool = animator.availablePoses.Where(p => query.matches(p)).ToArray();
            var alternatives = pool.Where(p => current == null || p.id != current.id).ToArray();
            var choices = alternatives.Length == 0 ? pool : alternatives;
            var index = WeightedSelection.index(choices.Select(p => p.weight), randomUnit());
            return index.HasValue ? choices[index.Value] : null;
        }

        internal bool sequenceAvailable(PetBehaviorSequence sequence)
        {
            PetPoseQuery? required = null;
            switch (sequence.id)
            {
                case PetSequenceID.sit: required = PetPoseQuery.sit; break;
                case PetSequenceID.lie:
                case PetSequenceID.sleep: required = PetPoseQuery.lieAwake; break;
                case PetSequenceID.pounce: required = PetPoseQuery.hop; break;
                case PetSequenceID.dive: required = PetPoseQuery.dive; break;
                case PetSequenceID.back: required = PetPoseQuery.back; break;
                case PetSequenceID.look: required = PetPoseQuery.look; break;
                case PetSequenceID.bored: required = PetPoseQuery.bored; break;
            }
            if (required.HasValue && !animator.availablePoses.Any(p => required.Value.matches(p))) return false;
            if (sequence.id == PetSequenceID.flee) return fleePose != null;
            return sequence.id != PetSequenceID.sleep || animator.availablePoses.Any(p => PetPoseQuery.sleep.matches(p));
        }

        internal bool startSequence(PetSequenceID id, PetSequenceTrigger trigger, double? durationUnit = null,
            CGPoint? interactionPoint = null)
        {
            if (pointer.isPressed || physics.isActive || (isPaused && trigger != PetSequenceTrigger.click)) return false;
            var definition = sequences.FirstOrDefault(s => s.id == id);
            if (definition == null || !sequenceAvailable(definition)) return false;
            if (trigger == PetSequenceTrigger.manual && (animator.activity == PetActivity.interaction || isClickSequence)) return false;
            if (trigger == PetSequenceTrigger.automatic &&
                (sequencePlayer.isActive || recoveryCooldown > 0 || rhythm.weight(definition, actionCategory) <= 0)) return false;
            cancelSequence();
            stopMotion();
            isManualAction = trigger == PetSequenceTrigger.manual;
            fleeClickPoint = id == PetSequenceID.flee ? interactionPoint : null;
            sequencePlayer.start(definition, trigger, durationUnit ?? randomUnit());
            rhythm.record(definition);
            applySequenceStep();
            return true;
        }

        internal void cancelSequence()
        {
            if (sequencePlayer.isActive)
            {
                rhythm.record(sequencePlayer.sequence);
                stopMotion();
            }
            sequencePlayer.cancel();
            fleeClickPoint = null;
            animator.effectOverride = null;
        }

        private void applySequenceStep()
        {
            var step = sequencePlayer.step;
            if (step == null) return;
            switch (step.action)
            {
                case PetBehaviorAction.pose:
                    var query = step.query;
                    var selected = choosePose(query) ?? (query == PetPoseQuery.sleep ? null : animator.defaultPose);
                    if (query == PetPoseQuery.sleep) actionCategory = PetPoseCategory.sleep;
                    else if (query == PetPoseQuery.lieAwake || query == PetPoseQuery.drowsy || query == PetPoseQuery.bored)
                        actionCategory = PetPoseCategory.lie;
                    else actionCategory = query == PetPoseQuery.sit ? PetPoseCategory.sit : PetPoseCategory.idle;
                    showStationaryPose(selected, step.transition);
                    animator.effectOverride = step.effect;
                    animator.setActivity(step.activity);
                    if (query == PetPoseQuery.sleep) rhythm.moved();
                    break;
                case PetBehaviorAction.poseID:
                    var exact = animator.availablePoses.FirstOrDefault(p => p.id == step.poseID) ?? animator.defaultPose;
                    showStationaryPose(exact, step.transition);
                    animator.effectOverride = step.effect;
                    animator.setActivity(step.activity);
                    actionCategory = exact == null ? PetPoseCategory.idle : exact.category;
                    break;
                case PetBehaviorAction.hold:
                    animator.effectOverride = step.effect;
                    animator.setActivity(step.activity);
                    actionCategory = PetPoseCategory.idle;
                    break;
                case PetBehaviorAction.locomotion:
                    actionCategory = PetPoseCategory.idle;
                    if (!beginLocomotion(step.locomotionType, manual: sequencePlayer.trigger == PetSequenceTrigger.manual,
                        fromSequence: true)) nextSequenceStep();
                    break;
                case PetBehaviorAction.flee:
                    actionCategory = PetPoseCategory.idle;
                    if (!isPaused && !beginFleeMovement()) nextSequenceStep();
                    break;
                case PetBehaviorAction.impulse:
                    if (!beginImpulse(step.impulse)) beginIdle();
                    break;
            }
        }

        private void finishSequence(PetBehaviorSequence definition)
        {
            if (definition != null) rhythm.record(definition);
            beginIdle(keepingPose: true);
            if (isPaused && pausedReactionPose != null)
            {
                animator.showPose(pausedReactionPose);
                actionCategory = pausedReactionCategory;
            }
            pausedReactionPose = null;
        }

        private void advanceSequence(double dt)
        {
            var definition = sequencePlayer.sequence;
            if (sequencePlayer.advance(dt, sequencePlayer.generation, unit: sequencePlayer.remaining <= dt ? randomUnit() : 0.5))
                applySequenceStep();
            else if (!sequencePlayer.isActive) finishSequence(definition);
        }

        private void nextSequenceStep()
        {
            var definition = sequencePlayer.sequence;
            if (sequencePlayer.next(sequencePlayer.generation, randomUnit())) applySequenceStep();
            else finishSequence(definition);
        }

        internal void chooseAndStartSequence(double? unitRandom = null)
        {
            if (isPaused || pointer.isPressed || physics.isActive || sequencePlayer.isActive || recoveryCooldown > 0) return;
            var choices = sequences.Where(sequenceAvailable).ToArray();
            var weights = new[] { 35.0 }.Concat(choices.Select(s => rhythm.weight(s, actionCategory)));
            var index = WeightedSelection.index(weights, unitRandom ?? randomUnit());
            if (!index.HasValue || index.Value == 0 || !startSequence(choices[index.Value - 1].id, PetSequenceTrigger.automatic))
                beginIdle(keepingPose: randomUnit() < 0.65);
        }

        private void startArrival(PetLocomotionType type)
        {
            var id = type == PetLocomotionType.run ? PetSequenceID.run : PetSequenceID.walk;
            var definition = sequences.FirstOrDefault(s => s.id == id);
            if (definition == null) { beginIdle(); return; }
            stopMotion();
            sequencePlayer.start(definition, PetSequenceTrigger.arrival, randomUnit());
            rhythm.record(definition);
            nextSequenceStep();
        }

        private void showThrowFlight(CGVector? initialVelocity = null)
        {
            var selected = animator.availablePoses.FirstOrDefault(p => p.id == throwFlightPoseID) ?? animator.defaultPose;
            var velocity = initialVelocity ?? physics.velocity;
            animator.throwRotationOverride = Math.Max(-14, Math.Min(14, -velocity.dx / 65));
            var mirror = selected != null && selected.allowMirroring && animator.facing == selected.nativeFacing;
            animator.showPose(selected, mirrored: mirror, crossfade: !initialVelocity.HasValue);
            animator.setActivity(PetActivity.@throw);
            updateThrowBounds();
        }

        private void updateThrowBounds()
        {
            if (!throwScreenFrame.HasValue) return;
            var content = animator.throwCollisionEnvelope(Size);
            var bounds = new PetScreenBounds(throwScreenFrame.Value, Size, content, margin: 4).fixingFloor(throwFloorY);
            throwBounds = bounds;
            throwTransitionPending = animator.previousSprite.HasValue;
            throwProfileChangeCount += 1;
            if (physics.isActive)
            {
                physics.constrain(bounds);
                move(physics.position);
            }
        }

        private void advanceThrowPresentation(PetPhysics.StepResult result, double dt)
        {
            throwPhase = result.phase;
            if (lockedLandingPoseID != null) return;
            if (Math.Abs(physics.velocity.dx) >= PetPhysics.stopSpeed)
                animator.setFacing(physics.velocity.dx < 0 ? PetFacing.left : PetFacing.right);

            // Classify exactly once, even when the same tick contains a wall collision.
            if (result.firstGroundImpact.HasValue)
            {
                var impact = result.firstGroundImpact.Value;
                throwLandingImpact = impact;
                var strength = throwLandingPolicy.classify(impact);
                throwLandingStrength = strength;
                var selected = strength == PetThrowLandingStrength.heavy ?
                    (choosePose(PetPoseQuery.fallen) ?? uprightLandingPose()) : uprightLandingPose();
                var mirror = selected != null && selected.allowMirroring && animator.facing != selected.nativeFacing;
                animator.throwRotationOverride = null;
                if (strength == PetThrowLandingStrength.light) selected = showStationaryPose(selected);
                else animator.showPose(selected, mirrored: mirror);
                lockedLandingPoseID = selected == null ? "fallback" : selected.id;
                animator.setActivity(PetActivity.landing);
                updateThrowBounds();
                landingFeedbackCount += 1;
                wallReactionRemaining = 0;
                return;
            }

            var wasReacting = wallReactionRemaining > 0;
            wallReactionRemaining = Math.Max(0, wallReactionRemaining - dt);
            if (result.wallImpactSpeed >= 350 && wallReactionRemaining <= 0)
            {
                animator.throwRotationOverride = Math.Max(-14, Math.Min(14, -physics.velocity.dx / 65));
                var reactions = animator.availablePoses.Where(p => PetPoseQuery.surprised.matches(p) && p.posture != PetPosture.fallen).ToArray();
                var index = WeightedSelection.index(reactions.Select(p => p.weight), randomUnit());
                animator.showPose(index.HasValue ? reactions[index.Value] :
                    animator.availablePoses.FirstOrDefault(p => p.id == throwFlightPoseID) ?? animator.defaultPose);
                animator.setActivity(PetActivity.@throw);
                updateThrowBounds();
                wallReactionRemaining = 0.35;
            }
            else if ((wasReacting || result.wallImpactSpeed > 0) && wallReactionRemaining <= 0)
                showThrowFlight();
            else if (wallReactionRemaining <= 0 && animator.currentPose != null)
                animator.setMirrorOverride(animator.currentPose.allowMirroring && animator.facing == animator.currentPose.nativeFacing);
        }

        private PetPose uprightLandingPose()
        {
            return choosePose(PetPoseQuery.sit) ?? choosePose(PetPoseQuery.neutral) ?? animator.defaultPose;
        }

        private void finishUserThrow()
        {
            throwPhase = PetPhysics.MotionPhase.settled;
            animator.throwRotationOverride = null;
            throwTransitionPending = false;
            throwRecoveryCount += 1;
            if (throwLandingStrength != PetThrowLandingStrength.heavy)
            {
                startRecoverySteps(PetSequenceTrigger.landing,
                    new PetBehaviorStep(PetBehaviorAction.hold, new Range(0.4, 0.8)) { effect = PetProgrammaticEffect.subtleBreathing });
                return;
            }
            var pool = animator.availablePoses.Where(p => throwRecoveryPoseIDs.Contains(p.id) && p.posture != PetPosture.restrained &&
                p.primaryCategory != PetPosePrimaryCategory.sleep && p.category != PetPoseCategory.sleep).ToArray();
            var index = WeightedSelection.index(pool.Select(p => p.weight), randomUnit());
            var rest = index.HasValue ? pool[index.Value] : choosePose(PetPoseQuery.landingRest) ?? uprightLandingPose();
            var upright = uprightLandingPose();
            startRecoverySteps(PetSequenceTrigger.landing,
                new PetBehaviorStep(rest == null ? PetBehaviorAction.hold : PetBehaviorAction.poseID, PetBehaviorTiming.throwRest)
                { poseID = rest == null ? null : rest.id, effect = PetProgrammaticEffect.subtleBreathing },
                new PetBehaviorStep(upright == null ? PetBehaviorAction.hold : PetBehaviorAction.poseID, new Range(2, 4))
                { poseID = upright == null ? null : upright.id, effect = PetProgrammaticEffect.subtleBreathing });
        }

        private void startRecoverySteps(PetSequenceTrigger trigger, params PetBehaviorStep[] steps)
        {
            var definition = new PetBehaviorSequence(PetSequenceID.recovery, 0, 2, 0, steps)
            { allowedFromStates = PetPoseCategories.allCases };
            sequencePlayer.start(definition, trigger, randomUnit());
            rhythm.record(definition);
            applySequenceStep();
        }

        internal void startRecovery(double impact, PetSequenceTrigger trigger)
        {
            cancelSequence();
            stopMotion();
            recoveryCooldown = PetLocomotion.recoveryDuration;
            actionCategory = PetPoseCategory.idle;
            if (impact < 300 && trigger != PetSequenceTrigger.dragWake)
            {
                startRecoverySteps(trigger, new PetBehaviorStep(PetBehaviorAction.hold, new Range(0.65, 0.65))
                { activity = PetActivity.landing });
                return;
            }
            var sit = new PetBehaviorStep(PetBehaviorAction.pose, new Range(1, 2))
            { query = PetPoseQuery.sit, effect = PetProgrammaticEffect.subtleBreathing };
            if (impact >= 650)
                startRecoverySteps(trigger, new PetBehaviorStep(PetBehaviorAction.pose, new Range(0.7, 1.3))
                    { query = PetPoseQuery.fallen, activity = PetActivity.landing },
                    new PetBehaviorStep(PetBehaviorAction.pose, new Range(0.5, 1)) { query = PetPoseQuery.landingRest }, sit);
            else
                startRecoverySteps(trigger, new PetBehaviorStep(PetBehaviorAction.pose, new Range(0.7, 1.2))
                    { query = PetPoseQuery.landingRest, activity = PetActivity.landing }, sit);
        }

        private bool beginImpulse(PetImpulseKind kind)
        {
            if (isPaused || pointer.isPressed || physics.isActive) return false;
            var range = currentBounds().originRange;
            var isDive = kind == PetImpulseKind.dive;
            var selected = choosePose(isDive ? PetPoseQuery.dive : PetPoseQuery.hop);
            if (selected == null || (isDive && origin.y - range.minY < 40)) return false;
            var drop = isDive ? 60 : 30;
            if (!isDive && origin.y - range.minY < 30)
            {
                selected = animator.availablePoses.FirstOrDefault(p => p.primaryCategory == PetPosePrimaryCategory.airborne &&
                    p.locomotionType == PetLocomotionType.jump && p.movementDirection == PetMovementDirection.any &&
                    p.emotion == PetEmotion.neutral);
                if (selected == null) return false;
            }
            var leftRoom = origin.x - range.minX;
            var rightRoom = range.maxX - origin.x;
            var left = leftRoom >= 110 && (rightRoom < 110 || animator.facing == PetFacing.left);
            if (!isDive && Math.Max(leftRoom, rightRoom) < 110) return false;
            var floor = Math.Max(range.minY, origin.y - drop);
            impulseBounds = new PetScreenBounds(new CGRect(range.minX, floor, range.width + Size.width, range.maxY + Size.height - floor), Size);
            impulseOrigin = origin;
            physicsSource = PhysicsSource.specialImpulse;
            var dx = isDive ? 0 : (left ? -180 : 180);
            animator.showPose(selected, mirrored: selected.allowMirroring && selected.movementDirection.unitVector().dx * dx < 0);
            animator.effectOverride = PetProgrammaticEffect.none;
            animator.setActivity(PetActivity.@throw);
            actionCategory = PetPoseCategory.special;
            physics.launch(origin, new CGVector(dx, isDive ? -240 : 200));
            rhythm.moved();
            return true;
        }

        internal void pointerDown(CGPoint point, double time)
        {
            PetWallSide? previousWall = wallClimb == null ? (PetWallSide?)null : wallClimb.side;
            pressedWhileAngry = isAngry;
            wokeByDrag = actionCategory == PetPoseCategory.sleep || activeSequenceID == PetSequenceID.sleep;
            if (wokeByDrag) rhythm.suppressSleep();
            if (activeSequenceID != PetSequenceID.flee)
            {
                cancelSequence();
                stopMotion();
            }
            dragWallSide = previousWall;
            pointer.begin(point, origin, time);
        }

        internal void pointerDragged(CGPoint point, double time)
        {
            var wasDragging = pointer.isDragging;
            pointer.update(point, time);
            if (!pointer.isDragging) return;
            if (!wasDragging)
            {
                var previousWall = dragWallSide;
                cancelSequence();
                stopMotion();
                dragWallSide = previousWall;
                actionCategory = PetPoseCategory.idle;
                rhythm.moved();
                animator.setActivity(PetActivity.drag);
            }
            move(currentBounds(point).clamped(pointer.proposedOrigin(point)));
            dragWallSide = PetEdgePlacementPolicy.side(worldOutline(animated: true), screenFrame(point), dragWallSide);
        }

        internal void pointerUp(CGPoint point, double time)
        {
            pointerDragged(point, time);
            var release = pointer.end(point, time);
            if (!release.HasValue) return;
            if (release.Value.wasDrag)
            {
                var velocity = release.Value.velocity;
                var speed = Geometry.hypot(velocity.dx, velocity.dy);
                var outline = worldOutline(animated: true);
                var frame = screenFrame(point);
                var side = PetEdgePlacementPolicy.side(outline, frame, dragWallSide);
                var corner = PetEdgePlacementPolicy.bottomCornerSide(outline, frame, dragWallSide);
                if (!isPaused && speed >= PetPhysics.throwThreshold)
                    beginUserThrow(velocity, speed);
                else if (speed < PetPhysics.throwThreshold && corner.HasValue)
                    beginCornerDrop(corner.Value);
                else if (!(speed < PetPhysics.throwThreshold && side.HasValue && beginDropHang(side.Value, outline)))
                    startRecovery(0, wokeByDrag ? PetSequenceTrigger.dragWake : PetSequenceTrigger.drop);
                dragWallSide = null;
                savePosition();
            }
            else interact(point, angryAtPress: pressedWhileAngry);
            pressedWhileAngry = false;
        }

        private void beginUserThrow(CGVector velocity, double speed)
        {
            throwRecoveryCount = 0;
            landingFeedbackCount = 0;
            lockedLandingPoseID = null;
            wallReactionRemaining = 0;
            throwPhase = PetPhysics.MotionPhase.airborne;
            physicsSource = PhysicsSource.userThrow;
            throwScreenFrame = screenFrame();
            throwFloorY = throwScreenFrame.Value.minY - 24 + 4;
            var flight = choosePose(PetPoseQuery.flight) ?? animator.defaultPose;
            throwFlightPoseID = flight == null ? null : flight.id;
            throwProfileChangeCount = 0;
            isManualAction = false;
            actionCategory = PetPoseCategory.idle;
            if (Math.Abs(velocity.dx) >= PetPhysics.stopSpeed)
                animator.setFacing(velocity.dx < 0 ? PetFacing.left : PetFacing.right);
            var factor = speed > PetPhysics.maximumSpeed ? PetPhysics.maximumSpeed / speed : 1;
            showThrowFlight(new CGVector(velocity.dx * factor, velocity.dy * factor));
            move(throwBounds.Value.clamped(origin));
            physics.launch(origin, velocity);
        }

        internal void pointerCanceled()
        {
            var wasDragging = pointer.isDragging;
            pointer.reset();
            pressedWhileAngry = false;
            dragWallSide = null;
            if (wasDragging)
            {
                beginIdle(keepingPose: true);
                savePosition();
            }
        }

        internal void setPaused(bool value)
        {
            if (isPaused == value) return;
            isPaused = value;
            pausedReactionPose = null;
            if (activeSequenceID == PetSequenceID.flee)
            {
                if (!value && sequencePlayer.index == 0 && !locomotion.isActive && wallClimb == null) applySequenceStep();
            }
            else if (wallClimb == null && !throwPhase.HasValue)
            {
                if (value)
                {
                    cancelSequence();
                    stopMotion();
                    animator.effectOverride = null;
                    animator.setActivity(PetActivity.idle);
                }
                else if (actionCategory == PetPoseCategory.sleep)
                    startSequence(PetSequenceID.wake, PetSequenceTrigger.naturalWake);
                else beginIdle();
            }
            savePosition();
        }

        internal string pauseMenuTitle { get { return isPaused ? "继续" : "暂停"; } }

        internal void togglePause() { setPaused(!isPaused); }

        internal void resetPosition()
        {
            pointer.reset();
            recoveryCooldown = 0;
            beginIdle();
            move(defaultOrigin());
            restingEdgeSide = null;
            dragWallSide = null;
            savePosition();
        }

        internal List<MenuEntry> contextMenu()
        {
            var actions = new List<MenuEntry>();
            var previews = new List<MenuEntry>();
            foreach (var category in PetPoseCategories.allCases)
            {
                var poses = animator.poses(category);
                if (poses.Length == 0) continue;
                var enabled = !pointer.isPressed && !physics.isActive &&
                    (animator.activity != PetActivity.interaction || category == PetPoseCategory.interaction);
                actions.Add(new MenuEntry(category.title(), () => previewPose(category), enabled));
                var items = poses.Select(p => new MenuEntry(string.IsNullOrEmpty(p.displayName) ? category.title() : p.displayName,
                    () => previewPose(p.id), enabled)).ToList();
                previews.Add(new MenuEntry(category.title(), children: items));
            }
            actions.Add(new MenuEntry(null));
            actions.Add(new MenuEntry("姿势预览", children: previews));

            var directions = new List<MenuEntry>();
            var safeBounds = currentBounds(safeInset: PetLocomotion.safeInset);
            foreach (var direction in PetMovementDirections.compass)
                directions.Add(new MenuEntry(direction.menuTitle(), () => beginLocomotion(direction: direction, manual: true),
                    canStartLocomotion && PetLocomotion.directedTarget(origin, direction, safeBounds).HasValue));
            var edgeCommands = new List<MenuEntry>();
            var edges = new[] { PetMovementDirection.left, PetMovementDirection.right, PetMovementDirection.up, PetMovementDirection.down };
            var edgeTitles = new[] { "走到左边缘", "走到右边缘", "走到上边缘", "走到底边缘" };
            var bounds = currentBounds();
            for (var i = 0; i < edges.Length; i++)
            {
                var direction = edges[i];
                edgeCommands.Add(new MenuEntry(edgeTitles[i], () => beginLocomotion(direction: direction, manual: true, toEdge: true),
                    canStartLocomotion && PetLocomotion.directedTarget(origin, direction, bounds).HasValue));
            }

            var debug = new List<MenuEntry>();
            var ids = new[] { PetSequenceID.sit, PetSequenceID.sleep, PetSequenceID.wake, PetSequenceID.angry,
                PetSequenceID.pounce, PetSequenceID.dive, PetSequenceID.recovery, PetSequenceID.back, PetSequenceID.bored };
            foreach (var id in ids)
            {
                var definition = sequences.FirstOrDefault(s => s.id == id);
                if (definition != null && sequenceAvailable(definition))
                    debug.Add(new MenuEntry(id.title(), () => startSequence(id, PetSequenceTrigger.manual),
                        !isPaused && !pointer.isPressed && !physics.isActive));
            }
            debug.Add(new MenuEntry("随机行为", () => { beginIdle(); chooseAndStartSequence(); }, !isPaused && !physics.isActive));

            var climb = new List<MenuEntry> { new MenuEntry("临时姿势，待补专用素材", enabled: false) };
            foreach (var side in new[] { PetWallSide.left, PetWallSide.right })
            {
                climb.Add(new MenuEntry(side.title() + "向上爬", () => beginWallClimb(side, true), canStartClimb));
                climb.Add(new MenuEntry(side.title() + "向下爬", () => beginWallClimb(side, false), canStartClimb));
            }
            climb.Add(new MenuEntry("结束爬墙", () => finishWallClimb(immediately: true), wallClimb != null));
            return new List<MenuEntry>
            {
                new MenuEntry(pauseMenuTitle, togglePause),
                new MenuEntry("互动", () => interact(), !physics.isActive),
                new MenuEntry("行走", () => beginWalk(manual: true), canStartLocomotion),
                new MenuEntry("跑动", () => beginLocomotion(type: PetLocomotionType.run, manual: true), canStartLocomotion),
                new MenuEntry("动作", children: actions),
                new MenuEntry("进阶", children: new List<MenuEntry>
                {
                    new MenuEntry("八向行走", children: directions),
                    new MenuEntry("走到屏幕边缘", children: edgeCommands),
                    new MenuEntry("爬墙", children: climb),
                    new MenuEntry("调试行为", children: debug)
                }),
                new MenuEntry(null),
                new MenuEntry("召回到主屏", resetPosition),
                new MenuEntry("退出 Nook", desktop.Quit)
            };
        }

        internal void setMenuOpen(bool value)
        {
            if (value) pointerCanceled();
            isMenuOpen = value;
        }

        private void move(CGPoint next)
        {
            if (origin.x == next.x && origin.y == next.y) return;
            origin = next;
            desktop.MoveTo(next);
            positionDirty = true;
        }

        internal void savePosition()
        {
            positionStore.save(origin, isPaused);
            positionDirty = false;
            saveElapsed = 0;
        }

        private PetScreenBounds currentBounds(CGPoint? point = null, double safeInset = 0)
        {
            if (physicsSource == PhysicsSource.userThrow && throwBounds.HasValue) return throwBounds.Value;
            var content = animator.visibleRect(Size, animated: pointer.isDragging);
            if ((activeSequenceID == PetSequenceID.flee || stationaryTransitionPending) && animator.previousSprite.HasValue)
                content = content.union(animator.visibleRect(Size, animator.previousSprite, animated: pointer.isDragging));
            return new PetScreenBounds(screenFrame(point), Size, content, margin: Math.Max(4, safeInset));
        }

        private PetScreenBounds boundsForPose(PetPose pose, bool mirrored)
        {
            var sprite = animator.spriteFor(pose);
            sprite.mirrorOverride = mirrored;
            return new PetScreenBounds(screenFrame(), Size, animator.visibleRect(Size, sprite, wallRotation: 0));
        }

        private CGPoint defaultOrigin()
        {
            var bounds = new PetScreenBounds(desktop.MainFrame, Size, animator.visibleRect(Size));
            return bounds.clamped(new CGPoint(bounds.originRange.maxX - 48, bounds.originRange.minY + 48));
        }

        internal void screenParametersChanged()
        {
            pointerCanceled();
            move(currentBounds().clamped(origin));
            cancelSequence();
            stopMotion();
            beginIdle();
            savePosition();
        }
    }
}
