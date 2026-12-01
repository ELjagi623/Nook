import AppKit
import SwiftUI

struct PetSprite {
    let resourceName: String
    let image: NSImage?
    let footBaseline: Double
    var scale: Double = 1
    var offsetX: Double = 0
    var offsetY: Double = 0
    var allowMirroring = true
    var nativeFacing: PetFacing = .right
    var mirrorOverride: Bool? = nil
    var alphaBounds = CGRect(x: 0, y: 0, width: 1, height: 1)
}

struct PetTransform {
    var scaleX: CGFloat = 1
    var scaleY: CGFloat = 1
    var offsetY: CGFloat = 0
    var rotation: Double = 0
}

@MainActor
final class PetAnimator: ObservableObject {
    private static var alphaCache: [String: CGRect] = [:]
    private struct Clip {
        let animation: PetAnimation
        let sprites: [PetSprite]
    }

    @Published private(set) var sprite: PetSprite
    @Published private(set) var previousSprite: PetSprite?
    @Published private(set) var transitionProgress: Double = 1
    @Published private(set) var pose = PetTransform()
    @Published private(set) var facing: PetFacing
    @Published private(set) var currentPose: PetPose?
    @Published var wallRotation: Double = 0
    let availablePoses: [PetPose]
    let defaultPose: PetPose?
    private static let maskEdge = 256
    private var alphaMasks: [String: [UInt8]] = [:]
    private let poseSprites: [String: PetSprite]
    private var transitionDuration: TimeInterval = 0.12
    var effectOverride: PetProgrammaticEffect?
    var throwRotationOverride: Double?

    var allowMirroring: Bool { sprite.allowMirroring }

    private(set) var activity: PetActivity = .idle
    private(set) var activityElapsed: TimeInterval = 0
    private(set) var animationName = "idle"
    private let nativeFacing: PetFacing
    private let fallback: PetSprite
    private let clips: [Clip]
    private var activeClip: Clip?
    private var clipElapsed: TimeInterval = 0
    private var transitionElapsed: TimeInterval = 0

    init(character: PetCharacter) {
        let baseline = Self.validBaseline(character.footBaseline)
        let fallback = PetSprite(
            resourceName: character.assetName,
            image: Self.loadImage(named: character.assetName, character: character),
            footBaseline: baseline, nativeFacing: character.nativeFacing,
            alphaBounds: Self.alphaBounds(of: Self.loadImage(named: character.assetName, character: character),
                                         key:(character.resourceDirectory?.path ?? "bundle")+"/"+character.assetName)
        )
        var resolved: [String: PetSprite] = [:]
        let available = character.poses.filter { pose in
            guard resolved[pose.id] == nil,
                  let image = Self.loadImage(named: pose.imageName, character: character) else { return false }
            resolved[pose.id] = PetSprite(
                resourceName: pose.imageName, image: image, footBaseline: Self.validBaseline(pose.footBaseline),
                scale: pose.scale.isFinite ? min(1.3, max(0.5, pose.scale)) : 1,
                offsetX: pose.offsetX.isFinite ? min(16, max(-16, pose.offsetX)) : 0,
                offsetY: pose.offsetY.isFinite ? min(12, max(-12, pose.offsetY)) : 0,
                allowMirroring: pose.allowMirroring, nativeFacing: pose.nativeFacing,
                alphaBounds: Self.alphaBounds(of: image,key:(character.resourceDirectory?.path ?? "bundle")+"/"+pose.imageName)
            )
            return true
        }
        availablePoses = available
        poseSprites = resolved
        defaultPose = available.first { $0.id == character.defaultPose } ?? available.first { $0.category == .idle }
        currentPose = defaultPose
        self.fallback = fallback
        sprite = defaultPose.flatMap { resolved[$0.id] } ?? fallback
        facing = character.nativeFacing
        nativeFacing = character.nativeFacing
        clips = character.animations.map { animation in
            let sprites = animation.frames.compactMap { frame -> PetSprite? in
                guard let image = Self.loadImage(named: frame.resourceName, character: character) else { return nil }
                return PetSprite(
                    resourceName: frame.resourceName,
                    image: image,
                    footBaseline: Self.validBaseline(frame.footBaseline ?? baseline),
                    allowMirroring: animation.allowMirroring, nativeFacing: character.nativeFacing
                )
            }
            return Clip(animation: animation, sprites: sprites)
        }
        animationName = defaultPose?.id ?? "idle"
        if available.isEmpty { play(.idle, activity: .idle) }
    }

    var mirrorScale: CGFloat {
        mirrorScale(for: sprite)
    }

    func visibleRect(in size: CGSize, sprite value: PetSprite? = nil, animated: Bool = false,
                     wallRotation override: Double? = nil) -> CGRect {
        let value = value ?? sprite
        let rotation = override ?? wallRotation
        let layout = PetSpriteLayout(container: size, imageSize: value.image?.size ?? CGSize(width: 1,height: 1),
                                     footBaseline: value.footBaseline, poseScale: value.scale,
                                     offsetX: value.offsetX, offsetY: value.offsetY, wallMounted: rotation != 0, alphaBounds:value.alphaBounds)
        return layout.visibleRect(alpha: value.alphaBounds, container: size, mirrored: mirrorScale(for: value) < 0,
                                  scaleX: animated ? pose.scaleX : 1, scaleY: animated ? pose.scaleY : 1,
                                  rotation: rotation + (animated ? pose.rotation : 0), offsetY: animated ? pose.offsetY : 0)
    }

    func throwCollisionEnvelope(in size: CGSize, includePrevious: Bool = true) -> CGRect {
        let values = [sprite] + (includePrevious ? previousSprite.map { [$0] } ?? [] : [])
        return values.reduce(CGRect.null) { result, value in
            let layout = PetSpriteLayout(container:size,imageSize:value.image?.size ?? CGSize(width:1,height:1),
                footBaseline:value.footBaseline,poseScale:value.scale,offsetX:value.offsetX,offsetY:value.offsetY,
                alphaBounds:value.alphaBounds)
            let normal = layout.visibleRect(alpha:value.alphaBounds,container:size,mirrored:mirrorScale(for:value) < 0,
                rotation:throwRotationOverride ?? 0)
            let compressed = activity == .landing ? layout.visibleRect(alpha:value.alphaBounds,container:size,
                mirrored:mirrorScale(for:value) < 0,scaleX:1.14,scaleY:0.87) : normal
            return result.union(normal).union(compressed)
        }
    }

    // Hit test in the view's top-down coordinates against what is actually drawn.
    func containsVisiblePixel(atViewPoint point: CGPoint, in size: CGSize) -> Bool {
        if let previous = previousSprite, transitionProgress < 1,
           layer(previous, covers: point, in: size) { return true }
        return transitionProgress > 0 && layer(sprite, covers: point, in: size)
    }

    // Inverse of the transform PetView applies: scale, then rotate about the anchor, then offset.
    private func layer(_ value: PetSprite, covers point: CGPoint, in container: CGSize) -> Bool {
        let layout = PetSpriteLayout(container: container, imageSize: value.image?.size ?? CGSize(width: 1, height: 1),
                                     footBaseline: value.footBaseline, poseScale: value.scale,
                                     offsetX: value.offsetX, offsetY: value.offsetY,
                                     wallMounted: wallRotation != 0, alphaBounds: value.alphaBounds)
        let width = layout.size.width, height = layout.size.height
        let scaleX = pose.scaleX * mirrorScale(for: value), scaleY = pose.scaleY
        guard width > 0, height > 0, scaleX != 0, scaleY != 0 else { return false }
        let pivotX = layout.anchor.x * width, pivotY = layout.anchor.y * height
        let dx = point.x - (layout.center.x - width / 2 + pivotX)
        let dy = point.y - pose.offsetY - (layout.center.y - height / 2 + pivotY)
        let radians = CGFloat((pose.rotation + wallRotation) * .pi / 180)
        let x = ((cos(radians) * dx + sin(radians) * dy) / scaleX + pivotX) / width
        let y = ((-sin(radians) * dx + cos(radians) * dy) / scaleY + pivotY) / height
        guard x >= 0, x < 1, y >= 0, y < 1 else { return false }
        // Without readable artwork keep the placeholder clickable so it can still be moved.
        guard let mask = alphaMask(for: value) else { return true }
        let edge = Self.maskEdge
        return mask[Int(y * CGFloat(edge)) * edge + Int(x * CGFloat(edge))] > 0
    }

    private func alphaMask(for value: PetSprite) -> [UInt8]? {
        if let cached = alphaMasks[value.resourceName] { return cached }
        guard let image = value.image,
              let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let edge = Self.maskEdge
        var pixels = [UInt8](repeating: 0, count: edge * edge)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: edge, height: edge, bitsPerComponent: 8,
                                          bytesPerRow: edge, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
            context.draw(cg, in: CGRect(x: 0, y: 0, width: edge, height: edge))
            return true
        }
        guard drawn else { return nil }
        alphaMasks[value.resourceName] = pixels
        return pixels
    }

    private static func alphaBounds(of image: NSImage?, key: String) -> CGRect {
        if let cached = alphaCache[key] { return cached }
        let full = CGRect(x:0,y:0,width:1,height:1)
        guard let image, let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return full }
        let bitmap = NSBitmapImageRep(cgImage: cg)
        guard bitmap.hasAlpha, !bitmap.isPlanar, bitmap.bitsPerSample == 8,
              let data = bitmap.bitmapData else { return full }
        let stride = bitmap.bitsPerPixel / 8
        let alphaIndex = bitmap.bitmapFormat.contains(.alphaFirst) ? 0 : bitmap.samplesPerPixel - 1
        var left = bitmap.pixelsWide, top = bitmap.pixelsHigh, right = 0, bottom = 0
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide where data[y*bitmap.bytesPerRow+x*stride+alphaIndex] > 0 {
                left = min(left,x); right = max(right,x+1); top = min(top,y); bottom = max(bottom,y+1)
            }
        }
        guard right > left, bottom > top else { return full }
        let rect = CGRect(x:Double(left)/Double(bitmap.pixelsWide), y:Double(top)/Double(bitmap.pixelsHigh),
                          width:Double(right-left)/Double(bitmap.pixelsWide), height:Double(bottom-top)/Double(bitmap.pixelsHigh))
        alphaCache[key] = rect
        return rect
    }

    func mirrorScale(for sprite: PetSprite) -> CGFloat {
        if let mirrored = sprite.mirrorOverride { return sprite.allowMirroring && mirrored ? -1 : 1 }
        return sprite.allowMirroring ? CGFloat(facing.rawValue / sprite.nativeFacing.rawValue) : 1
    }

    func poses(in category: PetPoseCategory) -> [PetPose] {
        availablePoses.filter { $0.category == category }
    }

    func sprite(for pose: PetPose?) -> PetSprite { pose.flatMap { poseSprites[$0.id] } ?? fallback }

    func choosePose(in categories: [PetPoseCategory], excluding id: String? = nil,
                    unitRandom: Double = Double.random(in: 0..<1)) -> PetPose? {
        let pool = availablePoses.filter { categories.contains($0.category) }
        let alternatives = pool.filter { $0.id != id }
        let candidates = alternatives.isEmpty ? pool : alternatives
        return WeightedSelection.index(weights: candidates.map(\.weight), unitRandom: unitRandom).map { candidates[$0] }
    }

    func showPose(_ pose: PetPose?, transition: TimeInterval = 0.12, mirrored: Bool? = nil, crossfade: Bool = true) {
        effectOverride = nil
        let resolved = pose.flatMap { requested in availablePoses.first { $0.id == requested.id } } ?? defaultPose
        currentPose = resolved
        activeClip = nil
        clipElapsed = 0
        animationName = resolved?.id ?? "idle"
        transitionDuration = max(0.01, transition)
        var next = resolved.flatMap { poseSprites[$0.id] } ?? fallback
        next.mirrorOverride = mirrored
        if !crossfade { previousSprite = nil; transitionProgress = 1 }
        replaceSprite(with: next, crossfade: crossfade)
    }

    var animationDuration: TimeInterval {
        guard let clip = activeClip else { return 0 }
        return Double(clip.sprites.count) * clip.animation.safeFrameInterval
    }

    func setFacing(_ value: PetFacing) {
        facing = value
    }

    func setMirrorOverride(_ mirrored: Bool) {
        guard sprite.mirrorOverride != mirrored else { return }
        sprite.mirrorOverride = mirrored
    }

    func play(_ kind: PetAnimationKind, activity: PetActivity, unitRandom: Double = Double.random(in: 0..<1)) {
        let candidates = clips.filter { $0.animation.kind == kind }
        let index = WeightedSelection.index(weights: candidates.map { $0.animation.weight }, unitRandom: unitRandom)
        activeClip = index.map { candidates[$0] }
        animationName = activeClip?.animation.name ?? kind.rawValue
        currentPose = kind == .walk ? choosePose(in: [.move]) ?? defaultPose :
            (kind == .interaction ? choosePose(in: [.interaction]) ?? currentPose : defaultPose)
        var still = currentPose.flatMap { poseSprites[$0.id] } ?? fallback
        if let clip = activeClip { still.allowMirroring = clip.animation.allowMirroring }
        if currentPose == nil { still.nativeFacing = nativeFacing }
        clipElapsed = 0
        setActivity(activity)
        transitionDuration = kind == .interaction ? 0.08 : 0.12
        replaceSprite(with: activeClip?.sprites.first ?? still, crossfade: true)
    }

    func setActivity(_ value: PetActivity) {
        activity = value
        activityElapsed = 0
        pose = proceduralPose(velocity: .zero)
    }

    func advance(by deltaTime: TimeInterval, velocity: CGVector = .zero, animate: Bool = true) {
        guard deltaTime.isFinite && deltaTime > 0 else { return }
        if animate { activityElapsed += deltaTime; clipElapsed += deltaTime }
        if let clip = activeClip,
           let index = clip.animation.frameIndex(at: clipElapsed, frameCount: clip.sprites.count) {
            replaceSprite(with: clip.sprites[index], crossfade: false)
        }
        if previousSprite != nil {
            transitionElapsed += deltaTime
            transitionProgress = min(1, transitionElapsed / transitionDuration)
            if transitionProgress >= 1 { previousSprite = nil }
        }
        if animate { pose = proceduralPose(velocity: velocity) }
    }

    private func replaceSprite(with next: PetSprite, crossfade: Bool) {
        guard sprite.resourceName != next.resourceName || sprite.footBaseline != next.footBaseline ||
              sprite.scale != next.scale || sprite.offsetX != next.offsetX || sprite.offsetY != next.offsetY ||
              sprite.allowMirroring != next.allowMirroring || sprite.nativeFacing != next.nativeFacing ||
              sprite.mirrorOverride != next.mirrorOverride else { return }
        if crossfade {
            previousSprite = sprite
            transitionElapsed = 0
            transitionProgress = 0
        }
        sprite = next
    }

    private func proceduralPose(velocity: CGVector) -> PetTransform {
        let t = activityElapsed
        switch activity {
        case .idle:
            let effect = effectOverride ?? currentPose?.preferredProgrammaticEffect ?? .breathing
            let period = effect == .slowBreathing ? 5.5 : 2.8
            let wave = sin(t * .pi * 2 / period)
            switch effect {
            case .none: return PetTransform()
            case .floating: return PetTransform(scaleY: 1 + 0.008 * wave, offsetY: -1.2 * (1 - cos(t * .pi * 2 / period)))
            case .subtleBreathing: return PetTransform(scaleY: 1 + 0.008 * wave)
            case .slowBreathing: return PetTransform(scaleY: 1 + 0.005 * wave)
            case .breathing: return PetTransform(scaleY: 1 + 0.016 * wave)
            case .tremble: return PetTransform(scaleY: 1 + 0.006 * wave, rotation: 0.65 * sin(t * 18))
            }
        case .walk:
            let period = hypot(velocity.dx, velocity.dy) >= 55 ? 0.30 : 0.42
            let wave = sin(t * .pi * 2 / period)
            let amplitude: CGFloat = currentPose?.primaryCategory == .locomotion ? 0.55 : 1
            return PetTransform(scaleY: 1 + 0.012 * amplitude * wave, offsetY: -2.8 * amplitude * abs(wave), rotation: 2.2 * Double(amplitude) * wave)
        case .interaction:
            if t < 0.12 {
                let squash = sin(.pi * t / 0.12)
                return PetTransform(scaleX: 1 + 0.16 * squash, scaleY: 1 - 0.15 * squash)
            }
            let u = min(1, (t - 0.12) / 0.48)
            let bounce = sin(.pi * u)
            return PetTransform(scaleX: 1 - 0.06 * bounce, scaleY: 1 + 0.07 * bounce, offsetY: -12 * bounce)
        case .drag:
            return PetTransform(rotation: max(-8, min(8, -Double(velocity.dx) / 90)))
        case .throw:
            return PetTransform(rotation: throwRotationOverride ?? max(-14, min(14, -Double(velocity.dx) / 65)))
        case .landing:
            let compression = max(0, cos(t * 15)) * exp(-t * 9)
            return PetTransform(scaleX: 1 + 0.14 * compression, scaleY: 1 - 0.13 * compression)
        }
    }

    private static func validBaseline(_ value: Double) -> Double {
        value.isFinite ? min(1, max(0.05, value)) : 1
    }

    private static func loadImage(named name: String, character: PetCharacter) -> NSImage? {
        if let directory = character.resourceDirectory {
            let file = directory.appendingPathComponent(name)
            let candidates = file.pathExtension.isEmpty ? [file, file.appendingPathExtension("png")] : [file]
            for url in candidates {
                if let image = NSImage(contentsOf: url), image.size.width > 0 && image.size.height > 0 { return image }
            }
        }
        guard let image = NSImage(named: name), image.size.width > 0 && image.size.height > 0 else { return nil }
        return image
    }
}
