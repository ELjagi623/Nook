using System;
using System.Collections.Generic;
using System.Linq;

namespace Nook
{
    struct CGPoint : IEquatable<CGPoint>
    {
        public double x, y;
        public static readonly CGPoint zero = new CGPoint();
        public CGPoint(double x, double y) { this.x = x; this.y = y; }
        public bool Equals(CGPoint other) { return x == other.x && y == other.y; }
        public override bool Equals(object other) { return other is CGPoint && Equals((CGPoint)other); }
        public override int GetHashCode() { return unchecked(x.GetHashCode() * 397 ^ y.GetHashCode()); }
        public static bool operator ==(CGPoint a, CGPoint b) { return a.Equals(b); }
        public static bool operator !=(CGPoint a, CGPoint b) { return !a.Equals(b); }
    }

    struct CGSize : IEquatable<CGSize>
    {
        public double width, height;
        public static readonly CGSize zero = new CGSize();
        public CGSize(double width, double height) { this.width = width; this.height = height; }
        public bool Equals(CGSize other) { return width == other.width && height == other.height; }
        public override bool Equals(object other) { return other is CGSize && Equals((CGSize)other); }
        public override int GetHashCode() { return unchecked(width.GetHashCode() * 397 ^ height.GetHashCode()); }
        public static bool operator ==(CGSize a, CGSize b) { return a.Equals(b); }
        public static bool operator !=(CGSize a, CGSize b) { return !a.Equals(b); }
    }

    struct CGVector
    {
        public double dx, dy;
        public static readonly CGVector zero = new CGVector();
        public CGVector(double dx, double dy) { this.dx = dx; this.dy = dy; }
    }

    struct CGRect : IEquatable<CGRect>
    {
        public CGPoint origin;
        public CGSize size;
        private readonly bool nullValue;
        public static readonly CGRect nullRect = new CGRect(true);
        public static readonly CGRect zero = new CGRect();

        private CGRect(bool nullValue)
        {
            this.nullValue = nullValue;
            origin = new CGPoint(double.PositiveInfinity, double.PositiveInfinity);
            size = CGSize.zero;
        }

        public CGRect(double x, double y, double width, double height)
            : this(new CGPoint(x, y), new CGSize(width, height)) { }

        public CGRect(CGPoint origin, CGSize size)
        {
            this.origin = origin;
            this.size = size;
            nullValue = false;
        }

        public bool isNull { get { return nullValue; } }
        public double width { get { return Math.Abs(size.width); } }
        public double height { get { return Math.Abs(size.height); } }
        public double minX { get { return origin.x + Math.Min(0, size.width); } }
        public double minY { get { return origin.y + Math.Min(0, size.height); } }
        public double maxX { get { return origin.x + Math.Max(0, size.width); } }
        public double maxY { get { return origin.y + Math.Max(0, size.height); } }
        public double midX { get { return origin.x + size.width * 0.5; } }
        public double midY { get { return origin.y + size.height * 0.5; } }

        public bool contains(CGPoint point)
        {
            return !isNull && point.x >= minX && point.x < maxX && point.y >= minY && point.y < maxY;
        }

        public bool intersects(CGRect other) { return !intersection(other).isNull; }

        public CGRect intersection(CGRect other)
        {
            if (isNull || other.isNull) return nullRect;
            double x = Math.Max(minX, other.minX), y = Math.Max(minY, other.minY);
            double w = Math.Min(maxX, other.maxX) - x, h = Math.Min(maxY, other.maxY) - y;
            return w < 0 || h < 0 ? nullRect : new CGRect(x, y, w, h);
        }

        public CGRect union(CGRect other)
        {
            if (isNull) return other;
            if (other.isNull) return this;
            double x = Math.Min(minX, other.minX), y = Math.Min(minY, other.minY);
            return new CGRect(x, y, Math.Max(maxX, other.maxX) - x, Math.Max(maxY, other.maxY) - y);
        }

        public CGRect insetBy(double dx, double dy)
        {
            if (isNull || width < dx * 2 || height < dy * 2) return nullRect;
            return new CGRect(minX + dx, minY + dy, width - dx * 2, height - dy * 2);
        }

        public CGRect offsetBy(double dx, double dy)
        {
            return isNull ? this : new CGRect(origin.x + dx, origin.y + dy, size.width, size.height);
        }

        public bool Equals(CGRect other)
        {
            return isNull == other.isNull && origin == other.origin && size == other.size;
        }
        public override bool Equals(object other) { return other is CGRect && Equals((CGRect)other); }
        public override int GetHashCode() { return unchecked(origin.GetHashCode() * 397 ^ size.GetHashCode()); }
        public static bool operator ==(CGRect a, CGRect b) { return a.Equals(b); }
        public static bool operator !=(CGRect a, CGRect b) { return !a.Equals(b); }
    }

    static class Geometry
    {
        public static bool isFinite(double value) { return !double.IsNaN(value) && !double.IsInfinity(value); }
        public static bool isFinite(CGPoint point) { return isFinite(point.x) && isFinite(point.y); }

        public static bool hasArea(CGRect rect)
        {
            return !rect.isNull && rect.width > 0 && rect.height > 0 &&
                isFinite(rect.minX) && isFinite(rect.minY) && isFinite(rect.maxX) && isFinite(rect.maxY);
        }

        public static double hypot(double x, double y)
        {
            double larger = Math.Max(Math.Abs(x), Math.Abs(y));
            if (larger == 0 || !isFinite(larger)) return larger;
            double ratio = Math.Min(Math.Abs(x), Math.Abs(y)) / larger;
            return larger * Math.Sqrt(1 + ratio * ratio);
        }
    }

    struct PetScreenBounds
    {
        public readonly CGRect originRange;
        private PetScreenBounds(CGRect originRange) { this.originRange = originRange; }

        public PetScreenBounds(CGRect visibleFrame, CGSize windowSize, CGRect visibleContent, double margin = 4)
        {
            if (!Geometry.hasArea(visibleContent))
            {
                this = new PetScreenBounds(visibleFrame, windowSize);
                return;
            }
            double gap = Geometry.isFinite(margin) ? Math.Max(0, margin) : 4;
            // Transparent margins may leave the work area. Keep a draggable panel overlap.
            double overlapX = Math.Min(72, windowSize.width), overlapY = Math.Min(72, windowSize.height);
            double minX = Math.Max(visibleFrame.minX - visibleContent.minX + gap, visibleFrame.minX - windowSize.width + overlapX);
            double minY = Math.Max(visibleFrame.minY - visibleContent.minY + gap, visibleFrame.minY - windowSize.height + overlapY);
            double maxX = Math.Min(visibleFrame.maxX - visibleContent.maxX - gap, visibleFrame.maxX - overlapX);
            double maxY = Math.Min(visibleFrame.maxY - visibleContent.maxY - gap, visibleFrame.maxY - overlapY);
            originRange = new CGRect(minX, minY, Math.Max(0, maxX - minX), Math.Max(0, maxY - minY));
        }

        public PetScreenBounds(CGRect visibleFrame, CGSize windowSize, double safeInset = 0)
        {
            double inset = Geometry.isFinite(safeInset) ? Math.Max(0, safeInset) : 0;
            double insetX = Math.Min(inset, Math.Max(0, visibleFrame.width - windowSize.width) / 2);
            double insetY = Math.Min(inset, Math.Max(0, visibleFrame.height - windowSize.height) / 2);
            originRange = new CGRect(visibleFrame.minX + insetX, visibleFrame.minY + insetY,
                Math.Max(0, visibleFrame.width - windowSize.width - insetX * 2),
                Math.Max(0, visibleFrame.height - windowSize.height - insetY * 2));
        }

        public PetScreenBounds fixingFloor(double y)
        {
            if (!Geometry.isFinite(y)) return this;
            return new PetScreenBounds(new CGRect(originRange.minX, y, originRange.width, Math.Max(0, originRange.maxY - y)));
        }

        public CGPoint clamped(CGPoint origin)
        {
            return new CGPoint(
                Geometry.isFinite(origin.x) ? Math.Min(originRange.maxX, Math.Max(originRange.minX, origin.x)) : originRange.minX,
                Geometry.isFinite(origin.y) ? Math.Min(originRange.maxY, Math.Max(originRange.minY, origin.y)) : originRange.minY);
        }
    }

    static class PetEdgePlacementPolicy
    {
        public const double enterGap = 18, leaveGap = 32, bottomCornerGap = enterGap;
        public static readonly Range hangDuration = new Range(18, 30);

        public static PetWallSide? side(CGRect outline, CGRect frame, PetWallSide? retaining = null)
        {
            if (!Geometry.hasArea(outline) || !outline.intersects(frame)) return null;
            double left = outline.minX - frame.minX, right = frame.maxX - outline.maxX;
            if (retaining.HasValue && (retaining == PetWallSide.left ? left : right) <= leaveGap) return retaining;
            if (Math.Min(left, right) <= enterGap) return left <= right ? PetWallSide.left : PetWallSide.right;
            return null;
        }

        public static PetWallSide? bottomCornerSide(CGRect outline, CGRect frame, PetWallSide? retaining = null)
        {
            return outline.minY - frame.minY <= bottomCornerGap ? side(outline, frame, retaining) : null;
        }
    }

    enum PetThrowLandingStrength { light, heavy }

    sealed class PetThrowLandingPolicy
    {
        // The middle band needs a meaningful actual descent as supporting evidence.
        public double heavyImpactSpeed, supportedImpactSpeed, supportingDropHeight;
        public PetThrowLandingPolicy(double heavyImpactSpeed = 750, double supportedImpactSpeed = 650,
            double supportingDropHeight = 160)
        {
            this.heavyImpactSpeed = heavyImpactSpeed;
            this.supportedImpactSpeed = supportedImpactSpeed;
            this.supportingDropHeight = supportingDropHeight;
        }

        public PetThrowLandingStrength classify(PetPhysics.LandingImpact impact)
        {
            return impact.verticalSpeed >= heavyImpactSpeed ||
                (impact.verticalSpeed >= supportedImpactSpeed && impact.dropHeight >= supportingDropHeight)
                ? PetThrowLandingStrength.heavy : PetThrowLandingStrength.light;
        }
    }

    sealed class PetPhysics
    {
        public struct LandingImpact
        {
            public readonly double verticalSpeed, horizontalSpeed, dropHeight;
            public LandingImpact(double verticalSpeed, double horizontalSpeed, double dropHeight)
            {
                this.verticalSpeed = verticalSpeed;
                this.horizontalSpeed = horizontalSpeed;
                this.dropHeight = dropHeight;
            }
        }

        public enum MotionPhase { airborne, rebound, groundSlide, settled }

        public struct StepResult
        {
            public LandingImpact? firstGroundImpact;
            public bool didLand, didBounce;
            public double landingSpeed, wallImpactSpeed;
            public PetWallSide? wallSide;
            public CGPoint? wallContactPosition, ceilingContactPosition;
            public MotionPhase phase;
        }

        public const double throwThreshold = 240, maximumSpeed = 1400, gravity = 1100, airDamping = 0.35,
            groundFriction = 4.5, wallRestitution = 0.55, ceilingRestitution = 0.35, floorRestitution = 0.22, stopSpeed = 12;

        public CGPoint position { get { return origin; } }
        public CGVector velocity { get { return motion; } }
        public bool isActive { get; private set; }
        private CGPoint origin;
        private CGVector motion;
        private bool hasTouchedGround;
        private double highestPreContactY;

        public void launch(CGPoint origin, CGVector velocity)
        {
            if (!Geometry.isFinite(origin) || !Geometry.isFinite(velocity.dx) || !Geometry.isFinite(velocity.dy))
            {
                stop(position);
                return;
            }
            this.origin = origin;
            hasTouchedGround = false;
            highestPreContactY = origin.y;
            double speed = Geometry.hypot(velocity.dx, velocity.dy);
            double scale = speed > maximumSpeed ? maximumSpeed / speed : 1;
            motion = new CGVector(velocity.dx * scale, velocity.dy * scale);
            isActive = true;
        }

        public void stop(CGPoint origin)
        {
            this.origin = origin;
            motion = CGVector.zero;
            isActive = false;
        }

        public void constrain(PetScreenBounds bounds) { origin = bounds.clamped(origin); }

        public StepResult advance(double elapsed, PetScreenBounds bounds)
        {
            var result = new StepResult();
            if (!isActive || !Geometry.isFinite(elapsed) || elapsed <= 0) return result;
            double duration = Math.Min(elapsed, 1.0 / 15);
            int substeps = Math.Max(1, (int)Math.Ceiling(duration / (1.0 / 120)));
            double dt = duration / substeps;
            var range = bounds.originRange;
            origin = bounds.clamped(origin);

            for (int step = 0; step < substeps; step++)
            {
                bool grounded = origin.y <= range.minY + 0.01 && motion.dy == 0;
                motion.dx *= Math.Exp(-(grounded ? groundFriction : airDamping) * dt);
                motion.dy = grounded ? 0 : motion.dy - gravity * dt;
                origin.x += motion.dx * dt;
                origin.y += motion.dy * dt;

                if (origin.x < range.minX)
                {
                    origin.x = range.minX;
                    if (motion.dx < 0) bounceOffWall(ref result, PetWallSide.left);
                }
                else if (origin.x > range.maxX)
                {
                    origin.x = range.maxX;
                    if (motion.dx > 0) bounceOffWall(ref result, PetWallSide.right);
                }
                if (origin.y > range.maxY)
                {
                    origin.y = range.maxY;
                    if (motion.dy > 0)
                    {
                        result.ceilingContactPosition = origin;
                        motion.dy = -motion.dy * ceilingRestitution;
                        result.didBounce = true;
                    }
                }
                if (!hasTouchedGround) highestPreContactY = Math.Max(highestPreContactY, origin.y);
                if (origin.y < range.minY)
                {
                    origin.y = range.minY;
                    if (motion.dy < 0)
                    {
                        double impact = -motion.dy;
                        if (!hasTouchedGround)
                            result.firstGroundImpact = new LandingImpact(impact, Math.Abs(motion.dx),
                                Math.Max(0, highestPreContactY - range.minY));
                        result.landingSpeed = Math.Max(result.landingSpeed, impact);
                        motion.dy = impact >= 160 ? impact * floorRestitution : 0;
                        result.didLand = true;
                        hasTouchedGround = true;
                    }
                }
                if (origin.y <= range.minY + 0.01 && motion.dy == 0 && Math.Abs(motion.dx) < stopSpeed)
                {
                    stop(new CGPoint(origin.x, range.minY));
                    break;
                }
            }
            result.phase = !isActive ? MotionPhase.settled :
                (origin.y <= range.minY + 0.01 && motion.dy == 0 ? MotionPhase.groundSlide :
                    (hasTouchedGround ? MotionPhase.rebound : MotionPhase.airborne));
            return result;
        }

        private void bounceOffWall(ref StepResult result, PetWallSide side)
        {
            result.wallSide = side;
            result.wallContactPosition = origin;
            result.wallImpactSpeed = Math.Max(result.wallImpactSpeed, Math.Abs(motion.dx));
            motion.dx = -motion.dx * wallRestitution;
            result.didBounce = true;
        }
    }

    sealed class PetPointerTracker
    {
        public struct Release
        {
            public readonly bool wasDrag;
            public readonly CGVector velocity;
            public Release(bool wasDrag, CGVector velocity) { this.wasDrag = wasDrag; this.velocity = velocity; }
        }

        private struct Sample
        {
            public readonly CGPoint position;
            public readonly double time;
            public Sample(CGPoint position, double time) { this.position = position; this.time = time; }
        }

        public const double dragThreshold = 5, sampleWindow = 0.12;
        public bool isPressed { get; private set; }
        public bool isDragging { get; private set; }
        public CGPoint startPoint { get; private set; }
        public CGPoint startOrigin { get; private set; }
        private readonly List<Sample> samples = new List<Sample>();

        public void begin(CGPoint point, CGPoint origin, double time)
        {
            reset();
            if (!Geometry.isFinite(point) || !Geometry.isFinite(time)) return;
            isPressed = true;
            startPoint = point;
            startOrigin = origin;
            samples.Add(new Sample(point, time));
        }

        public void update(CGPoint point, double time)
        {
            if (!isPressed || !Geometry.isFinite(point) || !Geometry.isFinite(time)) return;
            var last = samples[samples.Count - 1];
            if (time < last.time) return;
            if (Geometry.hypot(point.x - startPoint.x, point.y - startPoint.y) >= dragThreshold) isDragging = true;
            if (last.time == time) samples.RemoveAt(samples.Count - 1);
            samples.Add(new Sample(point, time));
            // Keep one anchor before the time window for coalesced mouse events.
            while (samples.Count > 2 && samples[1].time < time - sampleWindow) samples.RemoveAt(0);
        }

        public CGVector velocity
        {
            get
            {
                if (samples.Count < 2) return CGVector.zero;
                var first = samples[0];
                var last = samples[samples.Count - 1];
                if (last.time - first.time <= 0.001) return CGVector.zero;
                double startTime = Math.Max(first.time, last.time - sampleWindow);
                var startPosition = first.position;
                if (startTime > first.time)
                {
                    var next = samples[1];
                    double interval = next.time - first.time;
                    if (interval > 0)
                    {
                        double fraction = Math.Min(1, (startTime - first.time) / interval);
                        startPosition = new CGPoint(first.position.x + (next.position.x - first.position.x) * fraction,
                            first.position.y + (next.position.y - first.position.y) * fraction);
                    }
                }
                double duration = last.time - startTime;
                if (duration <= 0.001) return CGVector.zero;
                return new CGVector((last.position.x - startPosition.x) / duration,
                    (last.position.y - startPosition.y) / duration);
            }
        }

        public CGPoint proposedOrigin(CGPoint point)
        {
            return new CGPoint(startOrigin.x + point.x - startPoint.x, startOrigin.y + point.y - startPoint.y);
        }

        public Release? end(CGPoint point, double time)
        {
            if (!isPressed) return null;
            update(point, time);
            var release = new Release(isDragging, velocity);
            reset();
            return release;
        }

        public void reset()
        {
            isPressed = false;
            isDragging = false;
            samples.Clear();
        }
    }

    struct PetLocomotionMatch
    {
        public enum Reason { exact, mirrored, adjacent, anyDirection, generic, neutral }
        public readonly PetPose pose;
        public readonly bool mirrored;
        public readonly Reason reason;

        public PetLocomotionMatch(PetPose pose, bool mirrored, Reason reason)
        {
            this.pose = pose;
            this.mirrored = mirrored;
            this.reason = reason;
        }
    }

    static class PetLocomotionPoseSelector
    {
        private struct Nearby
        {
            public readonly PetPose pose;
            public readonly bool mirror;
            public readonly double distance;
            public Nearby(PetPose pose, bool mirror, double distance)
            {
                this.pose = pose;
                this.mirror = mirror;
                this.distance = distance;
            }
        }

        private static readonly Random randomSource = new Random();

        public static PetLocomotionMatch select(IEnumerable<PetPose> poses, PetPose defaultPose,
            PetLocomotionType type, PetMovementDirection direction, double? unitRandom = null)
        {
            double unit = unitRandom ?? randomSource.NextDouble();
            // Only explicitly registered ground-travel poses participate.
            var candidates = poses.Where(p => p.primaryCategory == PetPosePrimaryCategory.locomotion &&
                p.posture != PetPosture.airborne && p.locomotionType == type).ToArray();
            var angle = direction.angle();
            if (angle.HasValue)
            {
                var exact = pick(candidates.Where(p => p.matchingDirections.Contains(direction)), false,
                    PetLocomotionMatch.Reason.exact, unit);
                if (exact.HasValue) return exact.Value;
                var mirrored = pick(candidates.Where(p => p.allowMirroring &&
                    p.matchingDirections.Any(d => d.horizontallyMirrored() == direction)), true,
                    PetLocomotionMatch.Reason.mirrored, unit);
                if (mirrored.HasValue) return mirrored.Value;

                var nearby = new List<Nearby>();
                foreach (var pose in candidates)
                {
                    double tolerance = Geometry.isFinite(pose.directionMatchToleranceDegrees)
                        ? Math.Min(45, Math.Max(0, pose.directionMatchToleranceDegrees)) : 0;
                    foreach (var source in pose.matchingDirections)
                    {
                        tryAdjacent(nearby, pose, source, false, angle.Value, tolerance);
                        var flip = source.horizontallyMirrored();
                        if (pose.allowMirroring && flip != source)
                            tryAdjacent(nearby, pose, flip, true, angle.Value, tolerance);
                    }
                }
                if (nearby.Count > 0)
                {
                    double nearest = nearby.Min(entry => entry.distance);
                    var pool = nearby.Where(entry => Math.Abs(entry.distance - nearest) < 0.00001).ToArray();
                    int? index = WeightedSelection.index(pool.Select(entry => entry.pose.weight), unit);
                    if (index.HasValue)
                    {
                        var entry = pool[index.Value];
                        return new PetLocomotionMatch(entry.pose, entry.mirror, PetLocomotionMatch.Reason.adjacent);
                    }
                }
            }
            var any = pick(candidates.Where(p => p.matchingDirections.Contains(PetMovementDirection.any)),
                false, PetLocomotionMatch.Reason.anyDirection, unit);
            if (any.HasValue) return any.Value;
            var generic = pick(candidates.Where(p => p.matchingDirections.Contains(PetMovementDirection.none)),
                false, PetLocomotionMatch.Reason.generic, unit);
            if (generic.HasValue) return generic.Value;

            var fallback = poses.FirstOrDefault(p => p.primaryCategory == PetPosePrimaryCategory.neutral &&
                p.posture == PetPosture.standing) ??
                poses.FirstOrDefault(p => p.primaryCategory == PetPosePrimaryCategory.neutral && p.category == PetPoseCategory.idle) ??
                defaultPose;
            bool mirrorFallback = fallback != null && fallback.allowMirroring &&
                direction.unitVector().dx * (int)fallback.nativeFacing < -0.001;
            return new PetLocomotionMatch(fallback, mirrorFallback, PetLocomotionMatch.Reason.neutral);
        }

        private static PetLocomotionMatch? pick(IEnumerable<PetPose> candidates, bool mirror,
            PetLocomotionMatch.Reason reason, double unit)
        {
            var pool = candidates.ToArray();
            int? index = WeightedSelection.index(pool.Select(p => p.weight), unit);
            if (!index.HasValue) return null;
            return new PetLocomotionMatch(pool[index.Value], mirror, reason);
        }

        private static void tryAdjacent(List<Nearby> nearby, PetPose pose, PetMovementDirection source,
            bool mirror, double angle, double tolerance)
        {
            var sourceAngle = source.angle();
            if (!sourceAngle.HasValue) return;
            double distance = PetMovementDirections.angularDistance(sourceAngle.Value, angle);
            if (distance <= tolerance * Math.PI / 180 + 0.00001)
                nearby.Add(new Nearby(pose, mirror, distance));
        }
    }

    sealed class PetLocomotion
    {
        public const double safeInset = 0, minimumDistance = 180, maximumDistance = 600,
            maximumDuration = 18, recoveryDuration = 1;
        public static readonly Range walkDuration = new Range(9, 16);
        private static readonly Random randomSource = new Random();

        public CGPoint? targetPoint { get; private set; }
        public CGPoint position { get; private set; }
        public CGVector velocity { get; private set; }
        public PetMovementDirection direction { get; private set; }
        public PetLocomotionType type { get; private set; }
        public double remaining { get; private set; }
        public bool isActive { get { return targetPoint.HasValue; } }

        public PetLocomotion() { type = PetLocomotionType.walk; }

        public static Range speedRange(PetLocomotionType type)
        {
            return type == PetLocomotionType.run ? new Range(55, 100) : new Range(24, 45);
        }

        public static CGPoint? nearbyTarget(CGPoint origin, PetScreenBounds bounds,
            double maximumDistance = PetLocomotion.maximumDistance, Func<double> random = null)
        {
            if (!Geometry.isFinite(origin) || !Geometry.isFinite(maximumDistance) || maximumDistance < minimumDistance)
                return null;
            if (random == null) random = randomSource.NextDouble;
            for (int attempt = 0; attempt < 32; attempt++)
            {
                double angle = Math.Min(1, Math.Max(0, random())) * Math.PI * 2;
                double distance = minimumDistance + Math.Min(1, Math.Max(0, random())) * (maximumDistance - minimumDistance);
                var target = bounds.clamped(new CGPoint(origin.x + Math.Cos(angle) * distance, origin.y + Math.Sin(angle) * distance));
                double length = Geometry.hypot(target.x - origin.x, target.y - origin.y);
                if (length >= minimumDistance - 0.001 && length <= maximumDistance + 0.001) return target;
            }
            // A deterministic fallback handles corners and narrow work areas without endless retries.
            foreach (var direction in PetMovementDirections.compass)
            {
                var target = directedTarget(origin, direction, maximumDistance, bounds);
                if (target.HasValue && Geometry.hypot(target.Value.x - origin.x, target.Value.y - origin.y) >= minimumDistance)
                    return target;
            }
            return null;
        }

        public static CGPoint? directedTarget(CGPoint origin, PetMovementDirection direction, PetScreenBounds bounds)
        {
            return directedTarget(origin, direction, 96, bounds);
        }

        public static CGPoint? directedTarget(CGPoint origin, PetMovementDirection direction, double distance, PetScreenBounds bounds)
        {
            if (!direction.angle().HasValue || !Geometry.isFinite(origin) || !Geometry.isFinite(distance)) return null;
            CGVector unit = direction.unitVector();
            var range = bounds.originRange;
            double available = Math.Max(0, distance), entry = 0;
            if (!clipAxis(origin.x, unit.dx, range.minX, range.maxX, ref entry, ref available) ||
                !clipAxis(origin.y, unit.dy, range.minY, range.maxY, ref entry, ref available) ||
                available < Math.Max(1, entry))
                return null;
            return bounds.clamped(new CGPoint(origin.x + unit.dx * available, origin.y + unit.dy * available));
        }

        private static bool clipAxis(double value, double component, double lower, double upper,
            ref double entry, ref double available)
        {
            // Native windows can round the panel origin by half a point at a visual edge.
            if (Math.Abs(component) <= 0.001) return value >= lower - 0.500001 && value <= upper + 0.500001;
            double a = (lower - value) / component, b = (upper - value) / component;
            entry = Math.Max(entry, Math.Min(a, b));
            available = Math.Min(available, Math.Max(a, b));
            return true;
        }

        public bool start(CGPoint origin, CGPoint target, double speed, PetLocomotionType type,
            PetScreenBounds bounds, double durationLimit = maximumDuration)
        {
            stop(origin);
            if (!Geometry.isFinite(origin) || !Geometry.isFinite(target) ||
                !Geometry.isFinite(speed) || speed <= 0 || (type != PetLocomotionType.walk && type != PetLocomotionType.run))
                return false;
            var clamped = bounds.clamped(target);
            double dx = clamped.x - origin.x, dy = clamped.y - origin.y;
            double length = Geometry.hypot(dx, dy);
            if (length < 1) return false;
            targetPoint = clamped;
            velocity = new CGVector(dx / length * speed, dy / length * speed);
            direction = PetMovementDirections.resolved(velocity);
            this.type = type;
            remaining = Geometry.isFinite(durationLimit) ? Math.Min(90, Math.Max(0.1, durationLimit)) : maximumDuration;
            return true;
        }

        public void stop(CGPoint origin)
        {
            position = origin;
            targetPoint = null;
            velocity = CGVector.zero;
            direction = PetMovementDirection.none;
            remaining = 0;
        }

        // Returns true on arrival, timeout or a changed screen boundary.
        public bool advance(double elapsed, PetScreenBounds bounds)
        {
            if (!targetPoint.HasValue || !Geometry.isFinite(elapsed) || elapsed <= 0) return false;
            var target = targetPoint.Value;
            double dt = Math.Min(1.0 / 15, Math.Min(elapsed, remaining));
            double distance = Geometry.hypot(target.x - position.x, target.y - position.y);
            double speed = Geometry.hypot(velocity.dx, velocity.dy);
            if (distance <= speed * dt + 0.5)
            {
                stop(bounds.clamped(target));
                return true;
            }
            var proposed = new CGPoint(position.x + velocity.dx * dt, position.y + velocity.dy * dt);
            var next = bounds.clamped(proposed);
            position = next;
            remaining -= dt;
            direction = PetMovementDirections.resolved(velocity, direction);
            if (next != proposed || remaining <= 0)
            {
                stop(next);
                return true;
            }
            return false;
        }
    }

    enum PetWallSide { left, right }

    static class PetWallSideExtensions
    {
        public static string title(this PetWallSide side) { return side == PetWallSide.left ? "左侧" : "右侧"; }
    }

    sealed class PetWallClimb
    {
        public enum Phase { approaching, climbing, holding }
        public const double cooldown = 90, automaticChance = 0.12;
        public static readonly Range speedRange = new Range(18, 28), durationRange = new Range(6, 12);
        public readonly PetWallSide side;
        public bool upward, isCrying, isPlaced;
        public Phase phase;
        public double targetY, speed, remaining;

        public PetWallClimb(PetWallSide side, bool upward, bool isCrying = false, bool isPlaced = false,
            Phase phase = Phase.approaching, double targetY = 0, double speed = 0, double remaining = 0)
        {
            this.side = side;
            this.upward = upward;
            this.isCrying = isCrying;
            this.isPlaced = isPlaced;
            this.phase = phase;
            this.targetY = targetY;
            this.speed = speed;
            this.remaining = remaining;
        }

        public bool attach(CGPoint origin, PetScreenBounds bounds, double unit)
        {
            speed = PetBehaviorTiming.sample(speedRange, unit);
            double distance = speed * PetBehaviorTiming.sample(durationRange, unit);
            var range = bounds.originRange;
            if (upward && range.maxY - origin.y < 30) upward = false;
            else if (!upward && origin.y - range.minY < 30) upward = true;
            targetY = Math.Min(range.maxY, Math.Max(range.minY, origin.y + (upward ? distance : -distance)));
            if (Math.Abs(targetY - origin.y) < 1) return false;
            remaining = Math.Abs(targetY - origin.y) / speed + 0.1;
            phase = Phase.climbing;
            return true;
        }

        public Movement advance(CGPoint origin, double dt, PetScreenBounds bounds)
        {
            if (!Geometry.isFinite(dt) || dt <= 0) return new Movement(origin, false);
            remaining -= dt;
            double x = side == PetWallSide.left ? bounds.originRange.minX : bounds.originRange.maxX;
            var target = bounds.clamped(new CGPoint(x, targetY));
            double delta = target.y - origin.y;
            bool done = Math.Abs(delta) <= speed * dt + 0.5 || remaining <= 0;
            double y = done ? target.y : origin.y + (delta > 0 ? 1 : -1) * speed * dt;
            return new Movement(bounds.clamped(new CGPoint(x, y)), done);
        }

        public struct Movement
        {
            public readonly CGPoint Item1;
            public readonly bool Item2;
            public Movement(CGPoint position, bool done)
            {
                Item1 = position;
                Item2 = done;
            }
        }
    }

    struct PetSpriteLayout
    {
        public readonly CGSize size;
        public readonly CGPoint center, anchor;

        public PetSpriteLayout(CGSize container, CGSize imageSize, double footBaseline, double poseScale = 1,
            double offsetX = 0, double offsetY = 0, bool wallMounted = false, CGRect? alphaBounds = null)
        {
            double baseline = Geometry.isFinite(footBaseline) ? Math.Min(1, Math.Max(0.05, footBaseline)) : 1;
            var source = imageSize.width > 0 && imageSize.height > 0 ? imageSize : new CGSize(1, 1);
            double footLine = Math.Max(0, container.height - 24);
            double widthLimit = Math.Max(1, container.width - 60), heightLimit = Math.Max(1, container.height - 52);
            double scale = Math.Min(widthLimit / source.width, heightLimit / source.height) *
                (Geometry.isFinite(poseScale) ? Math.Min(1.3, Math.Max(0.5, poseScale)) : 1);
            var unit = new CGRect(0, 0, 1, 1);
            var alpha = alphaBounds.HasValue && Geometry.hasArea(alphaBounds.Value) ? alphaBounds.Value.intersection(unit) : unit;
            double x = container.width / 2 + (Geometry.isFinite(offsetX) ? offsetX : 0);
            double line = footLine + (Geometry.isFinite(offsetY) ? offsetY : 0);
            // Fit visible pixels around the contact line.
            scale = fitScale(scale, source.width * Math.Max(0, 0.5 - alpha.minX), x - 8);
            scale = fitScale(scale, source.width * Math.Max(0, alpha.maxX - 0.5), container.width - x - 8);
            scale = fitScale(scale, source.height * Math.Max(0, baseline - alpha.minY), line - 8);
            scale = fitScale(scale, source.height * Math.Max(0, alpha.maxY - baseline), container.height - line - 8);
            size = new CGSize(source.width * scale, source.height * scale);
            center = wallMounted ? new CGPoint(container.width / 2, container.height / 2) :
                new CGPoint(x, line - size.height * baseline + size.height / 2);
            anchor = new CGPoint(0.5, wallMounted ? 0.5 : baseline);
        }

        private static double fitScale(double scale, double pixels, double room)
        {
            return pixels > 0 ? Math.Min(scale, Math.Max(0, room) / pixels) : scale;
        }

        // Convert the drawn sprite's top-down layout to local, y-up motion coordinates.
        public CGRect visibleRect(CGRect alpha, CGSize container, bool mirrored = false,
            double scaleX = 1, double scaleY = 1, double rotation = 0, double offsetY = 0)
        {
            double pivotX = center.x + (anchor.x - 0.5) * size.width;
            double pivotY = container.height - center.y - (anchor.y - 0.5) * size.height;
            double spriteX = center.x + (alpha.midX - 0.5) * size.width;
            double spriteY = container.height - center.y + (0.5 - alpha.midY) * size.height;
            double radians = -rotation * Math.PI / 180;
            double sin = Math.Sin(radians), cos = Math.Cos(radians);
            double dx = (spriteX - pivotX) * scaleX * (mirrored ? -1 : 1), dy = (spriteY - pivotY) * scaleY;
            double x = pivotX + dx * cos - dy * sin, y = pivotY + dx * sin + dy * cos - offsetY;
            double halfWidth = alpha.width * size.width * Math.Abs(scaleX) * 0.5;
            double halfHeight = alpha.height * size.height * Math.Abs(scaleY) * 0.5;
            double radiusX = Math.Abs(cos) * halfWidth + Math.Abs(sin) * halfHeight;
            double radiusY = Math.Abs(sin) * halfWidth + Math.Abs(cos) * halfHeight;
            return new CGRect(x - radiusX, y - radiusY, 2 * radiusX, 2 * radiusY);
        }
    }
}
