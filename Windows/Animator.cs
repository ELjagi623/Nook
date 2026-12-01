using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;

namespace Nook
{
    internal sealed class PetImage
    {
        internal readonly Func<Stream> open;
        internal readonly CGSize size;
        internal readonly CGRect alphaBounds;
        internal Bitmap thumbnail;

        internal PetImage(Func<Stream> open, CGSize size, CGRect alphaBounds)
        {
            this.open = open;
            this.size = size;
            this.alphaBounds = alphaBounds;
        }
    }

    internal struct PetSprite
    {
        internal string resourceName;
        internal PetImage image;
        internal double footBaseline, scale, offsetX, offsetY;
        internal bool allowMirroring;
        internal PetFacing nativeFacing;
        internal bool? mirrorOverride;
        internal CGRect alphaBounds;

        internal PetSprite(string name, PetImage image, double baseline, PetFacing facing,
                           double scale = 1, double offsetX = 0, double offsetY = 0,
                           bool allowMirroring = true, bool useImageOutline = true)
        {
            resourceName = name;
            this.image = image;
            footBaseline = baseline;
            this.scale = scale;
            this.offsetX = offsetX;
            this.offsetY = offsetY;
            this.allowMirroring = allowMirroring;
            nativeFacing = facing;
            mirrorOverride = null;
            alphaBounds = useImageOutline && image != null ? image.alphaBounds : new CGRect(0, 0, 1, 1);
        }

        internal bool sameAs(PetSprite other)
        {
            return resourceName == other.resourceName && footBaseline == other.footBaseline &&
                scale == other.scale && offsetX == other.offsetX && offsetY == other.offsetY &&
                allowMirroring == other.allowMirroring && nativeFacing == other.nativeFacing &&
                mirrorOverride == other.mirrorOverride;
        }
    }

    internal struct PetTransform
    {
        internal readonly double scaleX, scaleY, offsetY, rotation;

        internal PetTransform(double scaleX, double scaleY = 1, double offsetY = 0, double rotation = 0)
        {
            this.scaleX = scaleX;
            this.scaleY = scaleY;
            this.offsetY = offsetY;
            this.rotation = rotation;
        }
    }

    internal sealed class PetAnimator : IDisposable
    {
        private sealed class Clip
        {
            internal PetAnimation animation;
            internal PetSprite[] sprites;
        }

        private readonly Dictionary<string, PetImage> images = new Dictionary<string, PetImage>();
        private readonly Dictionary<string, PetSprite> poseSprites = new Dictionary<string, PetSprite>();
        private readonly Queue<PetImage> thumbnails = new Queue<PetImage>();
        private readonly Random random = new Random();
        private readonly Clip[] clips;
        private readonly PetFacing nativeFacing;
        private readonly PetSprite fallback;
        private Clip activeClip;
        private double clipElapsed, transitionElapsed, transitionDuration = 0.12;

        internal PetSprite sprite { get; private set; }
        internal PetSprite? previousSprite { get; private set; }
        internal double transitionProgress { get; private set; }
        internal PetTransform pose { get; private set; }
        internal PetFacing facing { get; private set; }
        internal PetPose currentPose { get; private set; }
        internal double wallRotation { get; set; }
        internal readonly PetPose[] availablePoses;
        internal readonly PetPose defaultPose;
        internal PetProgrammaticEffect? effectOverride;
        internal double? throwRotationOverride;
        internal bool allowMirroring { get { return sprite.allowMirroring; } }
        internal PetActivity activity { get; private set; }
        internal double activityElapsed { get; private set; }
        internal string animationName { get; private set; }

        internal PetAnimator(PetCharacter character)
        {
            transitionProgress = 1;
            pose = new PetTransform(1);
            activity = PetActivity.idle;
            var baseline = validBaseline(character.footBaseline);
            nativeFacing = facing = character.nativeFacing;
            fallback = new PetSprite(character.assetName, loadImage(character.assetName, character.resourceDirectory),
                                     baseline, nativeFacing);
            var available = new List<PetPose>();
            foreach (var item in character.poses)
            {
                if (poseSprites.ContainsKey(item.id)) continue;
                var image = loadImage(item.imageName, character.resourceDirectory);
                if (image == null) continue;
                poseSprites.Add(item.id, new PetSprite(item.imageName, image, validBaseline(item.footBaseline),
                    item.nativeFacing, finiteClamp(item.scale, 0.5, 1.3, 1),
                    finiteClamp(item.offsetX, -16, 16, 0), finiteClamp(item.offsetY, -12, 12, 0), item.allowMirroring));
                available.Add(item);
            }
            availablePoses = available.ToArray();
            defaultPose = available.FirstOrDefault(item => item.id == character.defaultPose) ??
                          available.FirstOrDefault(item => item.category == PetPoseCategory.idle);
            currentPose = defaultPose;
            sprite = spriteFor(defaultPose);
            clips = character.animations.Select(animation =>
            {
                var frames = new List<PetSprite>();
                foreach (var frame in animation.frames)
                {
                    var image = loadImage(frame.resourceName, character.resourceDirectory);
                    if (image != null)
                        frames.Add(new PetSprite(frame.resourceName, image, validBaseline(frame.footBaseline ?? baseline),
                            nativeFacing, allowMirroring: animation.allowMirroring, useImageOutline: false));
                }
                return new Clip { animation = animation, sprites = frames.ToArray() };
            }).ToArray();
            animationName = defaultPose != null ? defaultPose.id : "idle";
            if (available.Count == 0) play(PetAnimationKind.idle, PetActivity.idle);
        }

        internal double mirrorScale { get { return mirrorScaleFor(sprite); } }

        internal double mirrorScaleFor(PetSprite value)
        {
            if (!value.allowMirroring) return 1;
            if (value.mirrorOverride.HasValue) return value.mirrorOverride.Value ? -1 : 1;
            return (double)facing / (double)value.nativeFacing;
        }

        internal PetSpriteLayout layoutFor(CGSize size, PetSprite value, bool wallMounted)
        {
            var sourceSize = value.image != null ? value.image.size : new CGSize(1, 1);
            return new PetSpriteLayout(size, sourceSize, value.footBaseline, value.scale, value.offsetX,
                                       value.offsetY, wallMounted, value.alphaBounds);
        }

        internal CGRect visibleRect(CGSize size, PetSprite? value = null, bool animated = false,
                                    double? wallRotation = null)
        {
            var layer = value ?? sprite;
            var rotation = wallRotation ?? this.wallRotation;
            var layout = layoutFor(size, layer, rotation != 0);
            return layout.visibleRect(layer.alphaBounds, size, mirrorScaleFor(layer) < 0,
                animated ? pose.scaleX : 1, animated ? pose.scaleY : 1,
                rotation + (animated ? pose.rotation : 0), animated ? pose.offsetY : 0);
        }

        internal CGRect throwCollisionEnvelope(CGSize size, bool includePrevious = true)
        {
            var result = throwEnvelopeFor(size, sprite);
            if (includePrevious && previousSprite.HasValue)
                result = result.union(throwEnvelopeFor(size, previousSprite.Value));
            return result;
        }

        private CGRect throwEnvelopeFor(CGSize size, PetSprite value)
        {
            var layout = layoutFor(size, value, false);
            var mirrored = mirrorScaleFor(value) < 0;
            var normal = layout.visibleRect(value.alphaBounds, size, mirrored, rotation: throwRotationOverride ?? 0);
            return activity == PetActivity.landing
                ? normal.union(layout.visibleRect(value.alphaBounds, size, mirrored, 1.14, 0.87))
                : normal;
        }

        internal PetPose[] poses(PetPoseCategory category)
        {
            return availablePoses.Where(item => item.category == category).ToArray();
        }

        internal PetSprite spriteFor(PetPose value)
        {
            PetSprite resolved;
            return value != null && poseSprites.TryGetValue(value.id, out resolved) ? resolved : fallback;
        }

        internal PetPose choosePose(IEnumerable<PetPoseCategory> categories, string excluding = null,
                                    double? unitRandom = null)
        {
            var pool = availablePoses.Where(item => categories.Contains(item.category)).ToArray();
            var alternatives = pool.Where(item => item.id != excluding).ToArray();
            var candidates = alternatives.Length == 0 ? pool : alternatives;
            var index = WeightedSelection.index(candidates.Select(item => item.weight), unitRandom ?? random.NextDouble());
            return index.HasValue ? candidates[index.Value] : null;
        }

        internal void showPose(PetPose value, double transition = 0.12, bool? mirrored = null, bool crossfade = true)
        {
            effectOverride = null;
            var resolved = value == null ? defaultPose :
                availablePoses.FirstOrDefault(item => item.id == value.id) ?? defaultPose;
            currentPose = resolved;
            activeClip = null;
            clipElapsed = 0;
            animationName = resolved != null ? resolved.id : "idle";
            transitionDuration = Math.Max(0.01, transition);
            var next = spriteFor(resolved);
            next.mirrorOverride = mirrored;
            if (!crossfade)
            {
                previousSprite = null;
                transitionProgress = 1;
            }
            replaceSprite(next, crossfade);
        }

        internal double animationDuration
        {
            get { return activeClip == null ? 0 : activeClip.sprites.Length * activeClip.animation.safeFrameInterval; }
        }

        internal void setFacing(PetFacing value)
        {
            facing = value;
        }

        internal void setMirrorOverride(bool mirrored)
        {
            var value = sprite;
            value.mirrorOverride = mirrored;
            sprite = value;
        }

        internal void play(PetAnimationKind kind, PetActivity activity, double? unitRandom = null)
        {
            var candidates = clips.Where(item => item.animation.kind == kind).ToArray();
            var index = WeightedSelection.index(candidates.Select(item => item.animation.weight), unitRandom ?? random.NextDouble());
            activeClip = index.HasValue ? candidates[index.Value] : null;
            animationName = activeClip != null ? activeClip.animation.name : kind.ToString();
            switch (kind)
            {
                case PetAnimationKind.walk:
                    currentPose = choosePose(new[] { PetPoseCategory.move }) ?? defaultPose;
                    break;
                case PetAnimationKind.interaction:
                    currentPose = choosePose(new[] { PetPoseCategory.interaction }) ?? currentPose;
                    break;
                default:
                    currentPose = defaultPose;
                    break;
            }
            var still = spriteFor(currentPose);
            if (activeClip != null) still.allowMirroring = activeClip.animation.allowMirroring;
            if (currentPose == null) still.nativeFacing = nativeFacing;
            clipElapsed = 0;
            setActivity(activity);
            transitionDuration = kind == PetAnimationKind.interaction ? 0.08 : 0.12;
            replaceSprite(activeClip != null && activeClip.sprites.Length > 0 ? activeClip.sprites[0] : still, true);
        }

        internal void setActivity(PetActivity value)
        {
            activity = value;
            activityElapsed = 0;
            pose = proceduralPose(CGVector.zero);
        }

        internal void advance(double deltaTime, CGVector velocity = default(CGVector), bool animate = true)
        {
            if (double.IsNaN(deltaTime) || double.IsInfinity(deltaTime) || deltaTime <= 0) return;
            if (animate)
            {
                activityElapsed += deltaTime;
                clipElapsed += deltaTime;
            }
            if (activeClip != null)
            {
                var index = activeClip.animation.frameIndex(clipElapsed, activeClip.sprites.Length);
                if (index.HasValue) replaceSprite(activeClip.sprites[index.Value], false);
            }
            if (previousSprite.HasValue)
            {
                transitionElapsed += deltaTime;
                transitionProgress = Math.Min(1, transitionElapsed / transitionDuration);
                if (transitionProgress >= 1) previousSprite = null;
            }
            if (animate) pose = proceduralPose(velocity);
        }

        private void replaceSprite(PetSprite next, bool crossfade)
        {
            if (sprite.sameAs(next)) return;
            if (crossfade)
            {
                previousSprite = sprite;
                transitionElapsed = 0;
                transitionProgress = 0;
            }
            sprite = next;
        }

        private PetTransform proceduralPose(CGVector velocity)
        {
            var time = activityElapsed;
            switch (activity)
            {
                case PetActivity.idle:
                    var effect = effectOverride ?? (currentPose == null
                        ? PetProgrammaticEffect.breathing : currentPose.preferredProgrammaticEffect);
                    var period = effect == PetProgrammaticEffect.slowBreathing ? 5.5 : 2.8;
                    var phase = time * Math.PI * 2 / period;
                    var breath = Math.Sin(phase);
                    switch (effect)
                    {
                        case PetProgrammaticEffect.none: return new PetTransform(1);
                        case PetProgrammaticEffect.floating:
                            return new PetTransform(1, 1 + 0.008 * breath, -1.2 * (1 - Math.Cos(phase)));
                        case PetProgrammaticEffect.subtleBreathing: return new PetTransform(1, 1 + 0.008 * breath);
                        case PetProgrammaticEffect.slowBreathing: return new PetTransform(1, 1 + 0.005 * breath);
                        case PetProgrammaticEffect.tremble:
                            return new PetTransform(1, 1 + 0.006 * breath, rotation: 0.65 * Math.Sin(time * 18));
                        default: return new PetTransform(1, 1 + 0.016 * breath);
                    }
                case PetActivity.walk:
                    var speed = Math.Sqrt(velocity.dx * velocity.dx + velocity.dy * velocity.dy);
                    var wave = Math.Sin(time * Math.PI * 2 / (speed >= 55 ? 0.30 : 0.42));
                    var amplitude = currentPose != null && currentPose.primaryCategory == PetPosePrimaryCategory.locomotion ? 0.55 : 1;
                    return new PetTransform(1, 1 + 0.012 * amplitude * wave, -2.8 * amplitude * Math.Abs(wave),
                                            2.2 * amplitude * wave);
                case PetActivity.interaction:
                    if (time < 0.12)
                    {
                        var squash = Math.Sin(Math.PI * time / 0.12);
                        return new PetTransform(1 + 0.16 * squash, 1 - 0.15 * squash);
                    }
                    var bounce = Math.Sin(Math.PI * Math.Min(1, (time - 0.12) / 0.48));
                    return new PetTransform(1 - 0.06 * bounce, 1 + 0.07 * bounce, -12 * bounce);
                case PetActivity.drag:
                    return new PetTransform(1, rotation: Math.Max(-8, Math.Min(8, -velocity.dx / 90)));
                case PetActivity.@throw:
                    return new PetTransform(1, rotation: throwRotationOverride ?? Math.Max(-14, Math.Min(14, -velocity.dx / 65)));
                case PetActivity.landing:
                    var compression = Math.Max(0, Math.Cos(time * 15)) * Math.Exp(-time * 9);
                    return new PetTransform(1 + 0.14 * compression, 1 - 0.13 * compression);
                default:
                    return new PetTransform(1);
            }
        }

        private static double validBaseline(double value)
        {
            return finiteClamp(value, 0.05, 1, 1);
        }

        private static double finiteClamp(double value, double minimum, double maximum, double fallback)
        {
            return double.IsNaN(value) || double.IsInfinity(value) ? fallback : Math.Max(minimum, Math.Min(maximum, value));
        }

        private PetImage loadImage(string name, string directory)
        {
            PetImage result;
            if (images.TryGetValue(name, out result)) return result;
            if (directory != null)
            {
                var path = Path.Combine(directory, name);
                if (File.Exists(path)) result = readImage(() => File.OpenRead(path));
                if (result == null && !Path.HasExtension(path) && File.Exists(path + ".png"))
                    result = readImage(() => File.OpenRead(path + ".png"));
            }
            if (result == null)
            {
                var resource = Path.HasExtension(name) ? name : name + ".png";
                result = readImage(() => Assembly.GetExecutingAssembly().GetManifestResourceStream(resource));
            }
            images.Add(name, result);
            return result;
        }

        private static PetImage readImage(Func<Stream> open)
        {
            try
            {
                using (var stream = open())
                {
                    if (stream == null) return null;
                    using (var source = new Bitmap(stream))
                        return new PetImage(open, new CGSize(source.Width, source.Height), alphaBounds(source));
                }
            }
            catch (ArgumentException) { return null; }
            catch (IOException) { return null; }
        }

        private static CGRect alphaBounds(Bitmap source)
        {
            var width = source.Width;
            var height = source.Height;
            var left = width;
            var top = height;
            var right = 0;
            var bottom = 0;
            var row = new byte[4 * width];
            var bits = source.LockBits(new Rectangle(0, 0, width, height), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            try
            {
                for (var y = 0; y < height; ++y)
                {
                    Marshal.Copy(IntPtr.Add(bits.Scan0, y * bits.Stride), row, 0, row.Length);
                    for (var x = 0; x < width; ++x)
                    {
                        if (row[x * 4 + 3] == 0) continue;
                        left = Math.Min(left, x);
                        right = Math.Max(right, x + 1);
                        top = Math.Min(top, y);
                        bottom = y + 1;
                    }
                }
            }
            finally { source.UnlockBits(bits); }
            return right > left && bottom > top
                ? new CGRect((double)left / width, (double)top / height,
                             (double)(right - left) / width, (double)(bottom - top) / height)
                : new CGRect(0, 0, 1, 1);
        }

        internal Bitmap imageFor(PetSprite value, int maximumEdge)
        {
            var image = value.image;
            if (image == null) return null;
            if (image.thumbnail != null) return image.thumbnail;
            using (var stream = image.open())
            using (var source = new Bitmap(stream))
            {
                var scale = Math.Min(1, Math.Min(512, maximumEdge) / (double)Math.Max(source.Width, source.Height));
                var width = Math.Max(1, (int)Math.Round(source.Width * scale));
                var height = Math.Max(1, (int)Math.Round(source.Height * scale));
                var thumbnail = new Bitmap(width, height, PixelFormat.Format32bppPArgb);
                try
                {
                    using (var painter = Graphics.FromImage(thumbnail))
                    using (var attributes = new ImageAttributes())
                    {
                        painter.CompositingMode = CompositingMode.SourceCopy;
                        painter.InterpolationMode = InterpolationMode.HighQualityBicubic;
                        painter.PixelOffsetMode = PixelOffsetMode.Half;
                        attributes.SetWrapMode(WrapMode.TileFlipXY);
                        painter.DrawImage(source, new Rectangle(0, 0, width, height), 0, 0, source.Width, source.Height,
                                          GraphicsUnit.Pixel, attributes);
                    }
                }
                catch
                {
                    thumbnail.Dispose();
                    throw;
                }
                if (thumbnails.Count == 4) discardThumbnail(thumbnails.Dequeue());
                image.thumbnail = thumbnail;
                thumbnails.Enqueue(image);
                return thumbnail;
            }
        }

        private static void discardThumbnail(PetImage value)
        {
            value.thumbnail.Dispose();
            value.thumbnail = null;
        }

        public void Dispose()
        {
            while (thumbnails.Count != 0) discardThumbnail(thumbnails.Dequeue());
        }
    }
}
