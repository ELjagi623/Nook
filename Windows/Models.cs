using System;
using System.Collections.Generic;
using System.Linq;

namespace Nook
{
    internal struct Range
    {
        public readonly double min, max;

        public Range(double min, double max)
        {
            this.min = min;
            this.max = max;
        }
    }

    internal enum PetPoseCategory { idle, sit, lie, sleep, interaction, angry, move, special, misc }
    internal enum PetProgrammaticEffect { breathing, floating, subtleBreathing, slowBreathing, tremble, none }
    internal enum PetPosePrimaryCategory { neutral, rest, sleep, emotion, interaction, locomotion, airborne, orientation, special }
    internal enum PetPosture { standing, sitting, lying, crouching, airborne, backFacing, headOnly, unknown, fallen, restrained }
    internal enum PetLocomotionType { none, walk, run, jump, hop, crawl, sneak }
    internal enum PetMovementDirection { none, up, upRight, right, downRight, down, downLeft, left, upLeft, any }
    internal enum PetEmotion { neutral, angry, sleepy, bored, annoyed, surprised, happy, sad, playful, unknown }
    internal enum PetInteractionRole { none, clickReaction, wakeReaction, dragReaction, landingReaction, angryReaction, happyReaction, specialReaction }
    internal enum PetAnimationKind { idle, walk, interaction }
    internal enum PetActivity { idle, walk, interaction, drag, @throw, landing }
    internal enum PetFacing { left = -1, right = 1 }

    internal static class PetPoseCategories
    {
        public static readonly PetPoseCategory[] allCases = (PetPoseCategory[])Enum.GetValues(typeof(PetPoseCategory));
        private static readonly string[] titles = { "待机", "坐下", "趴卧", "睡觉", "互动", "生气", "移动", "特殊姿势", "其他姿势" };

        public static string title(this PetPoseCategory category)
        {
            return titles[(int)category];
        }
    }

    internal static class PetMovementDirections
    {
        public static readonly PetMovementDirection[] compass = {
            PetMovementDirection.right, PetMovementDirection.upRight, PetMovementDirection.up, PetMovementDirection.upLeft,
            PetMovementDirection.left, PetMovementDirection.downLeft, PetMovementDirection.down, PetMovementDirection.downRight
        };
        private static readonly string[] menuTitles = {
            "停止移动", "向上行走", "向右上行走", "向右行走", "向右下行走", "向下行走", "向左下行走", "向左行走", "向左上行走", "任意方向"
        };

        public static double? angle(this PetMovementDirection direction)
        {
            int index = Array.IndexOf(compass, direction);
            return index < 0 ? (double?)null : index * Math.PI / 4;
        }

        public static CGVector unitVector(this PetMovementDirection direction)
        {
            double? value = direction.angle();
            return value.HasValue ? new CGVector(Math.Cos(value.Value), Math.Sin(value.Value)) : CGVector.zero;
        }

        public static PetMovementDirection horizontallyMirrored(this PetMovementDirection direction)
        {
            switch (direction)
            {
                case PetMovementDirection.left: return PetMovementDirection.right;
                case PetMovementDirection.right: return PetMovementDirection.left;
                case PetMovementDirection.upLeft: return PetMovementDirection.upRight;
                case PetMovementDirection.upRight: return PetMovementDirection.upLeft;
                case PetMovementDirection.downLeft: return PetMovementDirection.downRight;
                case PetMovementDirection.downRight: return PetMovementDirection.downLeft;
                default: return direction;
            }
        }

        public static string menuTitle(this PetMovementDirection direction)
        {
            return menuTitles[(int)direction];
        }

        public static PetMovementDirection resolved(CGVector velocity, PetMovementDirection previous = PetMovementDirection.none,
            double hysteresisDegrees = 7.5)
        {
            if (!Geometry.isFinite(velocity.dx) || !Geometry.isFinite(velocity.dy) ||
                Geometry.hypot(velocity.dx, velocity.dy) <= 0.001)
                return PetMovementDirection.none;
            double angle = Math.Atan2(velocity.dy, velocity.dx);
            double? old = previous.angle();
            if (old.HasValue && angularDistance(angle, old.Value) <=
                Math.PI / 8 + Math.Min(15, Math.Max(0, hysteresisDegrees)) * Math.PI / 180)
                return previous;
            int sector = (int)Math.Floor((angle + Math.PI / 8) / (Math.PI / 4));
            return compass[(sector % 8 + 8) % 8];
        }

        public static double angularDistance(double a, double b)
        {
            return Math.Abs(Math.Atan2(Math.Sin(a - b), Math.Cos(a - b)));
        }
    }

    internal static class PetFacings
    {
        public static PetFacing turned(this PetFacing facing)
        {
            return facing == PetFacing.left ? PetFacing.right : PetFacing.left;
        }
    }

    internal sealed class PetPose
    {
        public readonly string id, imageName;
        public readonly PetPoseCategory category;
        public double weight = 1;
        public Range durationRange = new Range(6, 15);
        public bool allowMirroring = true;
        public double footBaseline = 912.0 / 1024;
        public double scale = 1;
        public double offsetX = 0, offsetY = 0;
        public PetProgrammaticEffect preferredProgrammaticEffect = PetProgrammaticEffect.breathing;
        public PetFacing nativeFacing = PetFacing.right;
        public string sourceName = "", displayName = "";
        public PetPosePrimaryCategory primaryCategory = PetPosePrimaryCategory.neutral;
        public PetPosture posture = PetPosture.unknown;
        public PetLocomotionType locomotionType;
        public PetMovementDirection movementDirection;
        public PetMovementDirection[] movementDirections = new PetMovementDirection[0];
        public PetEmotion emotion;
        public PetInteractionRole interactionRole;
        public Range? preferredSpeedRange;
        public double directionMatchToleranceDegrees = 45;
        public bool isFullBody = true;

        public PetPose(string id, string imageName, PetPoseCategory category)
        {
            this.id = id;
            this.imageName = imageName;
            this.category = category;
        }

        public string poseID { get { return id; } }
        public PetMovementDirection[] matchingDirections
        {
            get { return movementDirections.Length == 0 ? new[] { movementDirection } : movementDirections; }
        }

        public double duration(double unitRandom = 0.5)
        {
            double lower = Geometry.isFinite(durationRange.min) ? Math.Max(0.1, durationRange.min) : 6;
            double upper = Math.Max(lower, Geometry.isFinite(durationRange.max) ? durationRange.max : 15);
            double unit = Geometry.isFinite(unitRandom) ? Math.Min(1, Math.Max(0, unitRandom)) : 0;
            return lower + (upper - lower) * unit;
        }
    }

    internal sealed class PetCharacter
    {
        public readonly string assetName;
        public double footBaseline = 1;
        public PetFacing nativeFacing = PetFacing.right;
        public PetAnimation[] animations = {
            new PetAnimation("idle", PetAnimationKind.idle),
            new PetAnimation("walk", PetAnimationKind.walk),
            new PetAnimation("interaction", PetAnimationKind.interaction) { loop = false }
        };
        public string id = "default", displayName = "Pet", defaultPose;
        public PetPose[] poses = new PetPose[0];
        public PetBehaviorOption[] behaviorOptions = PetBehaviorOption.defaults;
        public PetBehaviorSequence[] behaviorSequences = PetBehaviorSequence.defaults;
        public string[] throwRecoveryPoseIDs = new string[0];
        public string wallClimbPoseID, resourceDirectory = null;

        public PetCharacter(string assetName)
        {
            this.assetName = assetName;
        }
    }

    internal sealed class PetAnimationFrame
    {
        public readonly string resourceName;
        public double? footBaseline;

        public PetAnimationFrame(string resourceName, double? footBaseline = null)
        {
            this.resourceName = resourceName;
            this.footBaseline = footBaseline;
        }
    }

    internal sealed class PetAnimation
    {
        public readonly string name;
        public readonly PetAnimationKind kind;
        public PetAnimationFrame[] frames = new PetAnimationFrame[0];
        public double frameInterval = 1.0 / 12;
        public bool loop = true;
        public double weight = 1;
        public bool allowMirroring = true;

        public PetAnimation(string name, PetAnimationKind kind)
        {
            this.name = name;
            this.kind = kind;
        }

        public double safeFrameInterval
        {
            get { return Geometry.isFinite(frameInterval) && frameInterval > 0 ? Math.Max(1.0 / 120, frameInterval) : 1.0 / 12; }
        }
        public double framesPerSecond { get { return 1 / safeFrameInterval; } }

        public int? frameIndex(double elapsed, int frameCount)
        {
            if (frameCount <= 0)
                return null;
            double time = Geometry.isFinite(elapsed) ? Math.Max(0, elapsed) : 0;
            double interval = safeFrameInterval;
            if (loop)
                time %= interval * frameCount;
            return (int)Math.Min(frameCount - 1, Math.Floor(time / interval));
        }
    }

    internal static class WeightedSelection
    {
        public static int? index(IEnumerable<double> weights, double unitRandom)
        {
            var valid = weights.Select(weight => Geometry.isFinite(weight) && weight > 0 ? weight : 0).ToArray();
            double total = valid.Sum();
            if (!Geometry.isFinite(total) || total <= 0)
                return null;
            const double LargestUnitBelowOne = 0.99999999999999989;
            double unit = Geometry.isFinite(unitRandom) ? Math.Min(Math.Max(0, unitRandom), LargestUnitBelowOne) : 0;
            double target = unit * total;
            double cumulative = 0;
            int? last = null;
            for (int i = 0; i < valid.Length; i++)
            {
                cumulative += valid[i];
                if (valid[i] <= 0)
                    continue;
                if (target < cumulative)
                    return i;
                last = i;
            }
            return last;
        }
    }

    internal enum PetBehavior { idle, turn, walk, sit, lie, sleep, special }

    internal sealed class PetBehaviorOption
    {
        public readonly PetBehavior behavior;
        public readonly double weight;

        public PetBehaviorOption(PetBehavior behavior, double weight)
        {
            this.behavior = behavior;
            this.weight = weight;
        }

        public static readonly PetBehaviorOption[] defaults = {
            new PetBehaviorOption(PetBehavior.idle, 40), new PetBehaviorOption(PetBehavior.turn, 10),
            new PetBehaviorOption(PetBehavior.walk, 20), new PetBehaviorOption(PetBehavior.sit, 15),
            new PetBehaviorOption(PetBehavior.lie, 7), new PetBehaviorOption(PetBehavior.sleep, 3),
            new PetBehaviorOption(PetBehavior.special, 5)
        };
    }

    internal static class PetBehaviorTiming
    {
        public static readonly Range idle = new Range(20, 45), sit = new Range(18, 35), lie = new Range(25, 50),
            sleep = new Range(45, 90), decisionGap = new Range(8, 16), throwRest = new Range(2, 4);

        public static double sample(Range range, double unit)
        {
            double bounded = Geometry.isFinite(unit) ? Math.Min(1, Math.Max(0, unit)) : 0.5;
            return range.min + (range.max - range.min) * bounded;
        }

        public static double dwell(PetPose pose, double unit)
        {
            if (pose == null)
                return sample(idle, unit);
            switch (pose.category)
            {
                case PetPoseCategory.idle: return sample(idle, unit);
                case PetPoseCategory.sit: return sample(sit, unit);
                case PetPoseCategory.lie: return sample(lie, unit);
                case PetPoseCategory.sleep: return sample(sleep, unit);
                default: return pose.duration(unit);
            }
        }
    }

    internal enum PetPoseQuery
    {
        neutral, sit, lieAwake, sleep, drowsy, interaction, surprised, annoyed, angry, shout,
        prepare, hop, dive, flight, landingRest, fallen, back, look, bored, settle
    }

    internal static class PetPoseQueries
    {
        public static bool matches(this PetPoseQuery query, PetPose pose)
        {
            if (pose.posture == PetPosture.restrained)
                return false;
            bool full = pose.isFullBody && pose.posture != PetPosture.headOnly;
            switch (query)
            {
                case PetPoseQuery.neutral:
                    return pose.primaryCategory == PetPosePrimaryCategory.neutral && pose.category == PetPoseCategory.idle;
                case PetPoseQuery.sit:
                    return pose.primaryCategory == PetPosePrimaryCategory.rest && pose.posture == PetPosture.sitting;
                case PetPoseQuery.lieAwake:
                    return pose.posture == PetPosture.lying && (pose.primaryCategory == PetPosePrimaryCategory.rest || pose.emotion == PetEmotion.bored) &&
                        pose.emotion != PetEmotion.sleepy;
                case PetPoseQuery.sleep:
                    return pose.primaryCategory == PetPosePrimaryCategory.sleep;
                case PetPoseQuery.drowsy:
                    return full && pose.emotion == PetEmotion.sleepy && pose.primaryCategory != PetPosePrimaryCategory.sleep;
                case PetPoseQuery.interaction:
                    return pose.primaryCategory == PetPosePrimaryCategory.interaction && pose.interactionRole == PetInteractionRole.clickReaction &&
                        pose.posture != PetPosture.fallen;
                case PetPoseQuery.surprised:
                    return full && pose.emotion == PetEmotion.surprised;
                case PetPoseQuery.annoyed:
                    return full && pose.emotion == PetEmotion.annoyed && pose.posture != PetPosture.lying;
                case PetPoseQuery.angry:
                    return full && pose.primaryCategory == PetPosePrimaryCategory.emotion && pose.emotion == PetEmotion.angry;
                case PetPoseQuery.shout:
                    return pose.posture == PetPosture.headOnly && pose.emotion == PetEmotion.angry;
                case PetPoseQuery.prepare:
                    return pose.posture == PetPosture.crouching && pose.primaryCategory == PetPosePrimaryCategory.emotion;
                case PetPoseQuery.hop:
                    return pose.primaryCategory == PetPosePrimaryCategory.airborne && pose.emotion != PetEmotion.sad &&
                        (pose.locomotionType == PetLocomotionType.hop ||
                         (pose.locomotionType == PetLocomotionType.jump && pose.movementDirection == PetMovementDirection.any));
                case PetPoseQuery.dive:
                    return pose.primaryCategory == PetPosePrimaryCategory.airborne && pose.movementDirection == PetMovementDirection.down;
                case PetPoseQuery.flight:
                    return pose.primaryCategory == PetPosePrimaryCategory.airborne && pose.movementDirection == PetMovementDirection.any &&
                        pose.emotion == PetEmotion.neutral;
                case PetPoseQuery.landingRest:
                    return pose.posture == PetPosture.lying && pose.primaryCategory == PetPosePrimaryCategory.rest && pose.emotion != PetEmotion.sleepy;
                case PetPoseQuery.fallen:
                    return pose.posture == PetPosture.fallen && pose.emotion != PetEmotion.playful;
                case PetPoseQuery.back:
                    return pose.primaryCategory == PetPosePrimaryCategory.orientation && pose.posture == PetPosture.backFacing &&
                        pose.category == PetPoseCategory.special && full;
                case PetPoseQuery.look:
                    return pose.primaryCategory == PetPosePrimaryCategory.neutral && pose.posture == PetPosture.sitting;
                case PetPoseQuery.bored:
                    return pose.emotion == PetEmotion.bored && pose.posture == PetPosture.lying;
                case PetPoseQuery.settle:
                    return PetPoseQuery.sit.matches(pose) || PetPoseQuery.look.matches(pose);
                default:
                    return false;
            }
        }
    }

    internal enum PetSequenceID { sit, lie, sleep, wake, clickWake, click, annoyed, angry, walk, run, flee, pounce, dive, recovery, back, look, bored }
    internal enum PetSequenceTrigger { automatic, manual, click, naturalWake, dragWake, arrival, landing, drop }
    internal enum PetImpulseKind { pounce, dive }
    internal enum PetBehaviorAction { pose, poseID, hold, locomotion, flee, impulse }

    internal static class PetSequenceIDs
    {
        public static readonly PetSequenceID[] allCases = (PetSequenceID[])Enum.GetValues(typeof(PetSequenceID));
        private static readonly string[] titles = {
            "坐下休息", "趴卧休息", "趴下睡觉", "醒来", "点击唤醒", "点击反应", "不悦反应", "生气反应",
            "行走与停留", "跑动与停留", "哭着跑开", "短扑", "俯冲", "落地恢复", "转身背对", "抬头看看", "无聊趴卧"
        };

        public static string title(this PetSequenceID id)
        {
            return titles[(int)id];
        }
    }

    internal sealed class PetBehaviorStep
    {
        public readonly PetBehaviorAction action;
        public Range durationRange;
        public PetActivity activity;
        public PetProgrammaticEffect? effect;
        public bool interruptible = true;
        public double transition = 0.12;
        public PetPoseQuery query;
        public string poseID;
        public PetLocomotionType locomotionType;
        public PetImpulseKind impulse;

        public PetBehaviorStep(PetBehaviorAction action, Range durationRange)
        {
            this.action = action;
            this.durationRange = durationRange;
        }

        public double duration(double unit)
        {
            return PetBehaviorTiming.sample(durationRange, unit);
        }
    }

    internal sealed class PetBehaviorSequence
    {
        public readonly PetSequenceID id;
        public double weight;
        public readonly double cooldown, minimumIdleTime;
        public PetPoseCategory[] allowedFromStates = { PetPoseCategory.idle };
        public readonly PetBehaviorStep[] steps;

        public PetBehaviorSequence(PetSequenceID id, double weight, double cooldown, double minimumIdleTime, params PetBehaviorStep[] steps)
        {
            this.id = id;
            this.weight = weight;
            this.cooldown = cooldown;
            this.minimumIdleTime = minimumIdleTime;
            this.steps = steps;
        }

        private static PetBehaviorStep pose(PetPoseQuery query, Range duration, PetActivity activity = PetActivity.idle, PetProgrammaticEffect? effect = null)
        {
            return new PetBehaviorStep(PetBehaviorAction.pose, duration) {
                query = query, activity = activity, effect = effect,
                transition = activity == PetActivity.interaction ? 0.08 : 0.12
            };
        }

        public static readonly PetBehaviorSequence[] defaults = createDefaults(1);

        public static PetBehaviorSequence[] createDefaults(double runWeight)
        {
            var sit = pose(PetPoseQuery.sit, new Range(2, 4), effect: PetProgrammaticEffect.subtleBreathing);
            var drowsy = pose(PetPoseQuery.drowsy, new Range(1, 2));
            return new[] {
                new PetBehaviorSequence(PetSequenceID.sit, 20, 30, 8,
                    pose(PetPoseQuery.sit, PetBehaviorTiming.sit, effect: PetProgrammaticEffect.subtleBreathing)),
                new PetBehaviorSequence(PetSequenceID.lie, 5, 45, 25,
                    pose(PetPoseQuery.lieAwake, PetBehaviorTiming.lie), pose(PetPoseQuery.sit, new Range(8, 15))),
                new PetBehaviorSequence(PetSequenceID.sleep, 3, 120, 60,
                    pose(PetPoseQuery.lieAwake, new Range(8, 16)),
                    pose(PetPoseQuery.sleep, PetBehaviorTiming.sleep, effect: PetProgrammaticEffect.slowBreathing), drowsy, sit),
                new PetBehaviorSequence(PetSequenceID.wake, 0, 3, 0, drowsy, sit) {
                    allowedFromStates = new[] { PetPoseCategory.sleep, PetPoseCategory.lie, PetPoseCategory.idle }
                },
                new PetBehaviorSequence(PetSequenceID.clickWake, 0, 2, 0,
                    pose(PetPoseQuery.interaction, new Range(0.5, 0.8), PetActivity.interaction),
                    pose(PetPoseQuery.annoyed, new Range(0.5, 1)), pose(PetPoseQuery.neutral, new Range(0.5, 1))) {
                    allowedFromStates = new[] { PetPoseCategory.sleep, PetPoseCategory.idle }
                },
                new PetBehaviorSequence(PetSequenceID.click, 0, 0, 0,
                    pose(PetPoseQuery.interaction, new Range(0.5, 1.2), PetActivity.interaction)) { allowedFromStates = PetPoseCategories.allCases },
                new PetBehaviorSequence(PetSequenceID.annoyed, 0, 0, 0,
                    pose(PetPoseQuery.annoyed, new Range(0.7, 1.2), PetActivity.interaction),
                    pose(PetPoseQuery.neutral, new Range(0.5, 1))) { allowedFromStates = PetPoseCategories.allCases },
                new PetBehaviorSequence(PetSequenceID.angry, 0, 30, 0,
                    pose(PetPoseQuery.annoyed, new Range(0.5, 1)), pose(PetPoseQuery.angry, new Range(1, 2), effect: PetProgrammaticEffect.tremble),
                    pose(PetPoseQuery.shout, new Range(0.5, 0.9)), pose(PetPoseQuery.neutral, new Range(0.8, 1.3))) {
                    allowedFromStates = PetPoseCategories.allCases
                },
                new PetBehaviorSequence(PetSequenceID.walk, 9, 8, 12,
                    new PetBehaviorStep(PetBehaviorAction.locomotion, new Range(6, 6)) { locomotionType = PetLocomotionType.walk },
                    pose(PetPoseQuery.settle, new Range(8, 15))),
                new PetBehaviorSequence(PetSequenceID.run, runWeight, 18, 35,
                    new PetBehaviorStep(PetBehaviorAction.locomotion, new Range(6, 6)) { locomotionType = PetLocomotionType.run },
                    pose(PetPoseQuery.neutral, new Range(0.6, 1.2), PetActivity.landing), sit),
                new PetBehaviorSequence(PetSequenceID.flee, 0, 12, 0,
                    new PetBehaviorStep(PetBehaviorAction.flee, new Range(5, 5)),
                    pose(PetPoseQuery.neutral, new Range(0.8, 1.4), PetActivity.landing),
                    pose(PetPoseQuery.sit, new Range(4, 8), effect: PetProgrammaticEffect.subtleBreathing)) {
                    allowedFromStates = PetPoseCategories.allCases
                },
                new PetBehaviorSequence(PetSequenceID.pounce, 0.6, 35, 45,
                    pose(PetPoseQuery.prepare, new Range(0.4, 0.7)),
                    new PetBehaviorStep(PetBehaviorAction.impulse, new Range(2, 2)) { impulse = PetImpulseKind.pounce, interruptible = false },
                    pose(PetPoseQuery.landingRest, new Range(0.5, 0.9), PetActivity.landing), sit),
                new PetBehaviorSequence(PetSequenceID.dive, 0.15, 55, 60,
                    pose(PetPoseQuery.prepare, new Range(0.4, 0.7)),
                    new PetBehaviorStep(PetBehaviorAction.impulse, new Range(2, 2)) { impulse = PetImpulseKind.dive, interruptible = false },
                    pose(PetPoseQuery.landingRest, new Range(0.6, 1), PetActivity.landing), sit),
                new PetBehaviorSequence(PetSequenceID.recovery, 0, 2, 0,
                    pose(PetPoseQuery.landingRest, new Range(0.7, 1.2), PetActivity.landing), sit) { allowedFromStates = PetPoseCategories.allCases },
                new PetBehaviorSequence(PetSequenceID.back, 1, 60, 20,
                    pose(PetPoseQuery.back, new Range(4, 8)), pose(PetPoseQuery.neutral, new Range(1, 2))),
                new PetBehaviorSequence(PetSequenceID.look, 12, 20, 0,
                    pose(PetPoseQuery.look, new Range(12, 24))),
                new PetBehaviorSequence(PetSequenceID.bored, 2, 60, 55,
                    pose(PetPoseQuery.bored, new Range(20, 40)), pose(PetPoseQuery.sit, new Range(8, 15)))
            };
        }
    }

    internal sealed class PetSequencePlayer
    {
        public PetBehaviorSequence sequence { get; private set; }
        public int index { get; private set; }
        public double remaining { get; private set; }
        public ulong generation { get; private set; }
        public PetSequenceTrigger trigger { get; private set; }
        public PetBehaviorStep step { get { return isActive && index < sequence.steps.Length ? sequence.steps[index] : null; } }
        public bool isActive { get { return sequence != null; } }

        public void start(PetBehaviorSequence sequence, PetSequenceTrigger trigger, double unit = 0.5)
        {
            cancel();
            if (sequence.steps.Length == 0)
                return;
            this.sequence = sequence;
            this.trigger = trigger;
            remaining = sequence.steps[0].duration(unit);
        }

        public void cancel()
        {
            unchecked { generation++; }
            sequence = null;
            index = 0;
            remaining = 0;
        }

        public bool advance(double dt, ulong token, bool waitingForMotion = false, double unit = 0.5)
        {
            if (token != generation || !isActive || !Geometry.isFinite(dt) || dt <= 0)
                return false;
            remaining -= dt;
            return remaining <= 0 && !waitingForMotion && next(token, unit);
        }

        public bool next(ulong token, double unit = 0.5)
        {
            if (token != generation || !isActive)
                return false;
            index++;
            if (index >= sequence.steps.Length)
            {
                cancel();
                return false;
            }
            remaining = sequence.steps[index].duration(unit);
            return true;
        }
    }

    internal sealed class PetBehaviorRhythm
    {
        public double time { get; private set; }
        public double idleDuration { get; private set; }
        public readonly Dictionary<PetSequenceID, double> cooldownUntil = new Dictionary<PetSequenceID, double>();
        public readonly List<PetSequenceID> history = new List<PetSequenceID>(3);
        public double lastBehaviorTime { get; private set; }
        public int clickCount { get; private set; }
        private double lastClick = double.NegativeInfinity;
        public double lastMovementTime { get; private set; }

        public void advance(double dt, bool quiet)
        {
            if (!Geometry.isFinite(dt) || dt <= 0)
                return;
            time += dt;
            if (quiet)
                idleDuration += dt;
            if (time - lastClick >= 8)
                clickCount = 0;
        }

        public void moved()
        {
            idleDuration = 0;
            lastMovementTime = time;
        }

        public void record(PetBehaviorSequence sequence)
        {
            cooldownUntil[sequence.id] = time + sequence.cooldown;
            if (history.Count == 0 || history[history.Count - 1] != sequence.id)
            {
                if (history.Count == 3)
                    history.RemoveAt(0);
                history.Add(sequence.id);
            }
            lastBehaviorTime = time;
            if (sequence.id == PetSequenceID.wake || sequence.id == PetSequenceID.clickWake)
                suppressSleep();
        }

        public void suppressSleep()
        {
            cooldownUntil[PetSequenceID.sleep] = time + 75;
        }

        public bool isCooling(PetSequenceID id)
        {
            double until;
            return cooldownUntil.TryGetValue(id, out until) && time < until;
        }

        public PetSequenceID clicked()
        {
            clickCount = time - lastClick < 8 ? clickCount + 1 : 1;
            lastClick = time;
            if (clickCount >= 4 && !isCooling(PetSequenceID.angry))
                return PetSequenceID.angry;
            return clickCount >= 2 ? PetSequenceID.annoyed : PetSequenceID.click;
        }

        public double weight(PetBehaviorSequence sequence, PetPoseCategory state)
        {
            if (!(sequence.weight > 0) || !sequence.allowedFromStates.Contains(state) || idleDuration < sequence.minimumIdleTime ||
                isCooling(sequence.id) || (history.Count > 0 && history[history.Count - 1] == sequence.id))
                return 0;
            double weight = sequence.weight;
            if (history.Contains(sequence.id))
                weight *= 0.35;
            if (sequence.id == PetSequenceID.walk)
                weight *= time - lastMovementTime > 60 ? 1.4 : 0.65;
            if ((sequence.id == PetSequenceID.lie || sequence.id == PetSequenceID.sleep || sequence.id == PetSequenceID.bored) && idleDuration >= 75)
                weight *= 1.5;
            return weight;
        }
    }
}
