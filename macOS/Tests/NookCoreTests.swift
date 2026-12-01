import AppKit
import SwiftUI

@main
@MainActor
struct NookCoreTests {
    static var checks = 0

    static func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
        checks += 1
        precondition(condition(), "FAIL: \(message)")
    }

    static func near(_ a: CGFloat, _ b: CGFloat, tolerance: CGFloat = 0.001) -> Bool {
        abs(a - b) <= tolerance
    }

    static func main() {
        _ = NSApplication.shared
        testWeightsAndFrames()
        testPointer()
        testBoundsAndPersistence()
        testAnimatorAndFeet()
        testPhysics()
        testController()
        testPoseIntegration()
        testLocomotion()
        testArtSemantics()
        testChoreography()
        testThrowLandingAndRhythm()
        testChineseEdgesAndWallClimb()
        testClickFleeAndMovementScale()
        testThrowEdgeProfiles()
        testThrowStrengthAndShortRecovery()
        testEdgePlacementAndInwardSit()
        testBottomCornerPlacement()
        testWindowsParity()
        if let index = CommandLine.arguments.firstIndex(of: "--xcode-bundle"), index + 1 < CommandLine.arguments.count {
            testXcodeBundle(path: CommandLine.arguments[index + 1])
        }
        print("PASS: \(checks) checks across weights, frames, gestures, bounds, persistence, animator, feet, physics and controller")
    }

    static func testWeightsAndFrames() {
        expect(PetBehavior.choose(unitRandom: 0.1) == .idle, "idle weight")
        expect(PetBehavior.choose(unitRandom: 0.7) == .turn, "turn weight")
        expect(PetBehavior.choose(unitRandom: 0.9) == .walk, "walk weight")
        var counts = [0, 0, 0]
        for index in 0..<10_000 {
            let choice = PetBehavior.choose(unitRandom: Double(index) / 10_000)
            counts[PetBehavior.allCases.firstIndex(of: choice)!] += 1
        }
        expect(counts == [6500, 1500, 2000], "behavior pool has the expected distribution")
        expect(WeightedSelection.index(weights: [0, -2, .nan, 1], unitRandom: 0.1) == 3, "invalid weights ignored")
        expect(WeightedSelection.index(weights: [0, -1], unitRandom: 0.9) == nil, "empty weighted pool")
        expect(WeightedSelection.index(weights: [1, 3], unitRandom: 1) == 1, "unit random boundary")

        var animation = PetAnimation(name: "test", kind: .idle, frameInterval: 0.1)
        expect(animation.frameIndex(at: 0.21, frameCount: 3) == 2, "frame interval")
        expect(animation.frameIndex(at: 0.31, frameCount: 3) == 0, "loop restarts")
        expect(animation.frameIndex(at: 2, frameCount: 0) == nil, "empty frames")
        animation.loop = false
        expect(animation.frameIndex(at: 100, frameCount: 3) == 2, "non-loop holds last frame")
        animation.frameInterval = 0
        expect(animation.safeFrameInterval > 0, "invalid FPS safely falls back")
        let encoded = try! JSONEncoder().encode(animation)
        let decoded = try! JSONDecoder().decode(PetAnimation.self, from: encoded)
        expect(decoded.name == "test" && decoded.kind == .idle, "animation descriptors support future JSON packs")
        print("PASS weights and frame timing")
    }

    static func testPointer() {
        var pointer = PetPointerTracker()
        pointer.begin(at: CGPoint(x: 100, y: 100), origin: CGPoint(x: 300, y: 200), time: 1)
        pointer.update(at: CGPoint(x: 102, y: 103), time: 1.02)
        expect(!pointer.isDragging, "small movement remains a click")
        expect(pointer.end(at: CGPoint(x: 102, y: 103), time: 1.04)?.wasDrag == false, "click release")
        pointer.begin(at: .zero, origin: CGPoint(x: 300, y: 200), time: 2)
        pointer.update(at: CGPoint(x: 30, y: 20), time: 2.05)
        expect(pointer.isDragging, "movement exceeds drag threshold")
        expect(pointer.proposedOrigin(at: CGPoint(x: 30, y: 20)) == CGPoint(x: 330, y: 220), "window delta preserves grab offset")
        let fast = pointer.end(at: CGPoint(x: 60, y: 40), time: 2.1)!
        expect(fast.wasDrag && near(fast.velocity.dx, 600) && near(fast.velocity.dy, 400), "recent sample release velocity")
        pointer.begin(at: .zero, origin: .zero, time: 3)
        pointer.update(at: CGPoint(x: 80, y: 0), time: 3.05)
        let gentle = pointer.end(at: CGPoint(x: 80, y: 0), time: 3.5)!
        expect(gentle.wasDrag && gentle.velocity == .zero, "holding still before release cancels throw velocity")
        pointer.begin(at: .zero, origin: .zero, time: 4)
        pointer.update(at: CGPoint(x: 10, y: 0), time: 4)
        expect(pointer.velocity == .zero, "duplicate timestamps do not divide by zero")
        pointer.reset()
        expect(pointer.end(at: .zero, time: 5) == nil, "unmatched mouse up ignored")
        pointer.begin(at: .zero, origin: .zero, time: 6)
        pointer.update(at: CGPoint(x: 250, y: 0), time: 6.4)
        let coalesced = pointer.end(at: CGPoint(x: 250, y: 0), time: 6.401)!
        expect(coalesced.velocity.dx > PetPhysics.throwThreshold, "coalesced fast drag retains release velocity")
        pointer.begin(at: .zero, origin: .zero, time: 7)
        pointer.update(at: CGPoint(x: 250, y: 0), time: 7.4)
        let held = pointer.end(at: CGPoint(x: 250, y: 0), time: 7.6)!
        expect(held.velocity == .zero, "coalesced drag held stationary still releases gently")
        print("PASS click/drag threshold, grab offset and velocity history")
    }

    static func testBoundsAndPersistence() {
        let size = CGSize(width: 180, height: 180)
        let first = CGRect(x: 0, y: 40, width: 1440, height: 836)
        let second = CGRect(x: -1280, y: 20, width: 1280, height: 980)
        let bounds = PetScreenBounds(visibleFrame: first, windowSize: size)
        expect(bounds.clamped(CGPoint(x: -30, y: -100)) == CGPoint(x: 0, y: 40), "Dock and left boundary")
        expect(bounds.clamped(CGPoint(x: 2000, y: 2000)) == CGPoint(x: 1260, y: 696), "menu bar and right boundary")
        let small = PetScreenBounds(visibleFrame: CGRect(x: 10, y: 10, width: 100, height: 100), windowSize: size)
        expect(small.originRange.width == 0 && small.originRange.height == 0, "small work area never has negative ranges")

        let suite = "com.nook.tests.position.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = PetPositionStore(defaults: defaults)
        expect(store.restoredOrigin(visibleFrames: [first], windowSize: size) == nil, "first launch")
        store.save(origin: CGPoint(x: -800, y: 300), isPaused: true)
        expect(store.isPaused, "pause persisted")
        expect(store.restoredOrigin(visibleFrames: [first, second], windowSize: size) == CGPoint(x: -800, y: 300), "restore on secondary display")
        store.save(origin: CGPoint(x: 2000, y: 3000), isPaused: false)
        expect(store.restoredOrigin(visibleFrames: [first, second], windowSize: size) == nil, "removed monitor/off-screen position rejected")
        store.save(origin: CGPoint(x: 1400, y: 50), isPaused: false)
        expect(store.restoredOrigin(visibleFrames: [first], windowSize: size) == CGPoint(x: 1260, y: 50), "partial overlap safely clamped")
        defaults.set([Double.nan, 20], forKey: "nook.windowOrigin")
        expect(store.restoredOrigin(visibleFrames: [first], windowSize: size) == nil, "nonfinite saved position rejected")
        print("PASS screen bounds and persisted position recovery")
    }

    static func testAnimatorAndFeet() {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let directory = root.appendingPathComponent("Nook/Assets.xcassets/\(AppDelegate.initialCharacter.assetName).imageset")
        let pngName = "\(AppDelegate.initialCharacter.assetName).png"
        if FileManager.default.fileExists(atPath: directory.appendingPathComponent(pngName).path) {
            var singlePNG = AppDelegate.initialCharacter
            singlePNG = PetCharacter(assetName: pngName, footBaseline: singlePNG.footBaseline, resourceDirectory: directory)
            let actual = PetAnimator(character: singlePNG)
            expect(actual.sprite.image != nil, "provided single PNG decodes successfully")
            actual.play(.walk, activity: .walk)
            actual.advance(by: 0.1)
            expect(actual.sprite.image != nil && actual.pose.offsetY < 0, "single PNG retains content and uses procedural walk fallback")
        }
        let missing = PetAnimator(character: PetCharacter(assetName: "Missing-Test-Asset"))
        expect(missing.sprite.image == nil, "missing static resource uses the built-in view placeholder")
        missing.play(.walk, activity: .walk)
        missing.advance(by: 0.1)
        expect(missing.activity == .walk && missing.pose.offsetY < 0, "missing walk frames still animate")
        missing.play(.interaction, activity: .interaction)
        missing.advance(by: 0.06)
        expect(missing.pose.scaleY < 1 && missing.pose.scaleX > 1, "click squash")
        missing.advance(by: 0.22)
        expect(missing.pose.offsetY < 0, "click bounce")
        missing.setActivity(.drag)
        missing.advance(by: 0.01, velocity: CGVector(dx: 1000, dy: 0))
        expect(abs(missing.pose.rotation) <= 8 && missing.pose.rotation != 0, "drag tilt bounded")
        missing.setActivity(.throw)
        missing.advance(by: 0.01, velocity: CGVector(dx: -1000, dy: 0))
        expect(abs(missing.pose.rotation) <= 14 && missing.pose.rotation > 0, "throw tilt follows speed")
        missing.setActivity(.landing)
        expect(missing.pose.scaleY < 1, "landing starts compressed")
        missing.advance(by: 0.65)
        expect(abs(missing.pose.scaleY - 1) < 0.001, "landing recovers")
        missing.setFacing(.left)
        expect(missing.mirrorScale == -1, "left facing mirrors right-native character")

        // Apple system images are test fixtures; no character artwork is generated or downloaded.
        let first = NSImage.touchBarAddTemplateName
        let second = NSImage.touchBarRemoveTemplateName
        let character = PetCharacter(assetName: first, animations: [
            PetAnimation(name: "idle-sequence", kind: .idle, frames: [.init(resourceName: first), .init(resourceName: "Missing-Frame"), .init(resourceName: second)], frameInterval: 0.1),
            PetAnimation(name: "no-mirror", kind: .walk, allowMirroring: false),
            PetAnimation(name: "interaction-frame", kind: .interaction, frames: [.init(resourceName: second)], loop: false)
        ])
        let animator = PetAnimator(character: character)
        expect(animator.sprite.image != nil, "single static image loads")
        animator.advance(by: 0.11)
        expect(animator.sprite.resourceName == second, "missing sequence frame skipped without a blank frame")
        animator.advance(by: 0.1)
        expect(animator.sprite.resourceName == first, "sequence loops")
        animator.play(.walk, activity: .walk)
        animator.setFacing(.left)
        expect(animator.sprite.image != nil && animator.mirrorScale == 1, "no-mirror honored with static fallback")
        animator.play(.interaction, activity: .interaction)
        expect(animator.sprite.image != nil, "switch retains valid current content")
        expect(animator.previousSprite?.image != nil && animator.transitionProgress == 0, "old image stays visible at switch start")
        animator.advance(by: 0.04)
        expect(animator.previousSprite?.image != nil && animator.transitionProgress > 0 && animator.transitionProgress < 1, "both layers present during crossfade")
        animator.advance(by: 0.07)
        expect(animator.previousSprite == nil && animator.transitionProgress == 1, "transition ends with the new image visible")

        for imageSize in [CGSize(width: 200, height: 100), CGSize(width: 100, height: 200), CGSize(width: 500, height: 500)] {
            for foot in [0.8, 0.95, 1.0] {
                let layout = PetSpriteLayout(container: CGSize(width: 180, height: 180), imageSize: imageSize, footBaseline: foot)
                let feet = layout.center.y - layout.size.height / 2 + layout.size.height * layout.anchor.y
                expect(near(feet, 156), "varying source sizes keep a common foot baseline")
                expect(near(layout.size.width / layout.size.height, imageSize.width / imageSize.height), "aspect ratio preserved")
            }
        }
        print("PASS static/missing-frame fallback, sequence playback, procedural feedback and foot alignment")
    }

    static func testPhysics() {
        let bounds = PetScreenBounds(visibleFrame: CGRect(x: 0, y: 40, width: 800, height: 600), windowSize: CGSize(width: 180, height: 180))
        var body = PetPhysics()
        body.launch(from: CGPoint(x: 500, y: 200), velocity: CGVector(dx: 900, dy: 500))
        var landed = false
        var bounced = false
        for _ in 0..<600 {
            let result = body.advance(by: 1.0 / 60, within: bounds)
            landed = landed || result.didLand
            bounced = bounced || result.didBounce
            expect(body.position == bounds.clamped(body.position), "throw never leaves visible work area")
        }
        expect(landed && bounced, "throw hits a wall and lands")
        expect(!body.isActive && body.velocity == .zero && near(body.position.y, 40), "friction settles the pet at the bottom")
        body.launch(from: CGPoint(x: 300, y: 300), velocity: CGVector(dx: 10000, dy: 10000))
        expect(near(hypot(body.velocity.dx, body.velocity.dy), PetPhysics.maximumSpeed), "throw speed capped with direction retained")
        let result = body.advance(by: 1, within: bounds)
        expect(body.position == bounds.clamped(body.position), "long frame is safely capped")
        _ = result
        body.launch(from: CGPoint(x: 300, y: 459), velocity: CGVector(dx: 0, dy: 800))
        expect(body.advance(by: 1.0 / 60, within: bounds).didBounce && body.velocity.dy < 0, "ceiling bounce")
        body.launch(from: CGPoint(x: 300, y: 40), velocity: CGVector(dx: 0, dy: -400))
        expect(body.advance(by: 1.0 / 60, within: bounds).didLand, "downward throw at the floor lands")
        body.launch(from: CGPoint(x: 300, y: 200), velocity: .zero)
        _ = body.advance(by: 1.0 / 60, within: bounds)
        expect(body.position.y < 200 && body.velocity.dy < 0, "gravity uses macOS upward-positive coordinates")
        body.launch(from: .zero, velocity: CGVector(dx: CGFloat.nan, dy: 0))
        expect(!body.isActive, "invalid velocity cannot enter the integrator")

        let large = PetScreenBounds(visibleFrame: CGRect(x: 0, y: 0, width: 4000, height: 2000), windowSize: CGSize(width: 180, height: 180))
        var positions: [CGPoint] = []
        for fps in [30, 60, 120] {
            var simulation = PetPhysics()
            simulation.launch(from: CGPoint(x: 1000, y: 1000), velocity: CGVector(dx: 400, dy: 300))
            for _ in 0..<(fps / 2) { _ = simulation.advance(by: 1 / Double(fps), within: large) }
            positions.append(simulation.position)
        }
        expect(positions.allSatisfy { abs($0.x - positions[0].x) < 3 && abs($0.y - positions[0].y) < 3 }, "physics stable at 30/60/120 FPS")
        print("PASS throw speed cap, gravity, walls/ceiling, landing, friction, frame stalls and FPS stability")
    }

    static func testController() {
        expect(!NSScreen.screens.isEmpty, "WindowServer screens required for native controller tests")
        let suite = "com.nook.tests.controller.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let controller = PetWindowController(character: PetCharacter(assetName: "Missing-Test-Asset"), defaults: defaults)
        defer { controller.shutdown() }
        let window = controller.panel
        window.orderFrontRegardless()
        expect(window.frame.size == CGSize(width: 180, height: 180), "small pet panel")
        expect(!window.isOpaque && window.backgroundColor.alphaComponent == 0 && !window.hasShadow, "transparent panel")
        expect(window.level == .floating && !window.hidesOnDeactivate && !window.styleMask.contains(.titled), "floating borderless panel")
        let before = window.frame.origin
        controller.animator.setFacing(.left)
        controller.beginLocomotion(direction: .left, speedUnit: 0.5)
        for _ in 0..<30 { controller.advance(by: 1.0 / 60) }
        expect(before.x - window.frame.minX >= 10 && near(window.frame.minY, before.y), "displayed panel retains subpixel movement and walks at least 10pt in 0.5s")
        expect(controller.animator.facing == .left && controller.animator.mirrorScale == -1, "left walk facing")
        controller.setPaused(true)
        let paused = window.frame.origin
        let pausedPhase = controller.animator.activityElapsed
        for _ in 0..<600 { controller.advance(by: 1.0 / 60) }
        expect(window.frame.origin == paused && controller.animator.activityElapsed == pausedPhase, "pause freezes automatic motion and animation")
        controller.pointerDown(at: CGPoint(x: 400, y: 300), time: 10)
        controller.pointerDragged(at: CGPoint(x: 360, y: 320), time: 10.1)
        controller.pointerUp(at: CGPoint(x: 360, y: 320), time: 10.5)
        expect(window.frame.origin != paused, "manual drag works while paused")
        expect(controller.animator.activity == .landing, "gentle placement feedback")
        controller.pointerDown(at: CGPoint(x: 400, y: 300), time: 11)
        controller.pointerUp(at: CGPoint(x: 400, y: 300), time: 11.1)
        expect(controller.animator.activity == .interaction, "controller click dispatch")
        controller.setPaused(false)
        let start = window.frame.origin
        controller.pointerDown(at: CGPoint(x: 400, y: 300), time: 12)
        controller.pointerDragged(at: CGPoint(x: 360, y: 320), time: 12.05)
        controller.pointerUp(at: CGPoint(x: 330, y: 340), time: 12.1)
        expect(controller.physics.isActive && controller.animator.activity == .throw, "fast native pointer pipeline launches inertia")
        let released = window.frame.origin
        controller.advance(by: 1.0 / 60)
        expect(window.frame.origin != released && window.frame.origin != start, "throw advances the actual panel after release")
        controller.setPaused(true)
        let stopped = window.frame.origin
        for _ in 0..<60 { controller.advance(by: 1.0 / 60) }
        expect(controller.physics.isActive && window.frame.origin == stopped, "pause freezes in-progress inertia for Resume")
        controller.setPaused(false)
        for _ in 0..<80 { controller.advance(by: 1.0 / 60) }
        controller.resetPosition()
        let visible = window.screen?.visibleFrame ?? NSScreen.main!.visibleFrame
        window.setFrameOrigin(CGPoint(x: visible.maxX - 180, y: visible.minY + 60))
        controller.animator.setFacing(.right)
        controller.beginLocomotion(direction: .left, speedUnit: 0.5)
        expect(controller.animator.facing == .left, "edge walk chooses available direction")
        for _ in 0..<120 { controller.advance(by: 1.0 / 60) }
        expect(visible.contains(window.frame), "automatic walk stays in visible frame")
        let menu = controller.contextMenu()
        for name in ["暂停", "互动", "行走", "召回到主屏", "退出 Nook"] {
            expect(menu.item(withTitle: name)?.action != nil, "menu action exists: \(name)")
        }
        expect(menu.item(withTitle: "暂停")!.isEnabled && menu.item(withTitle: "继续") == nil, "single pause toggle")
        controller.savePosition()
        let restored = PetWindowController(character: PetCharacter(assetName: "Missing-Test-Asset"), defaults: defaults)
        expect(restored.panel.frame.origin == window.frame.origin, "next controller launch restores actual window position")
        restored.shutdown()
        controller.resetPosition()
        expect(visible.contains(window.frame), "reset is inside work area")
        print("PASS panel movement, pause/manual drag, click, menu actions, reset and relaunch restoration")
    }
    static func testPoseIntegration() {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        var pack = CharacterCatalog.initial
        pack.resourceDirectory = root.appendingPathComponent(".build/Nook.app/Contents/Resources")
        let animator = PetAnimator(character: pack)
        expect(animator.availablePoses.count == pack.poses.count, "every registered PNG pose decodes")
        expect(animator.currentPose?.id == pack.defaultPose, "pack default pose")
        expect(Set(pack.poses.map(\.id)).count == pack.poses.count, "unique pose IDs")
        expect(Set(pack.poses.map(\.imageName)).count == pack.poses.count, "one asset per independent pose")
        expect(Set(pack.poses.map(\.sourceName)).count == pack.poses.count, "unique source mappings")
        expect(pack.poses.allSatisfy { !$0.sourceName.isEmpty && !$0.displayName.isEmpty && $0.posture != .unknown }, "every pack pose has visual semantics")
        let sourceData = pack.poses.compactMap { try? Data(contentsOf: pack.resourceDirectory!.appendingPathComponent($0.imageName + ".png")) }
        expect(sourceData.count == pack.poses.count && Set(sourceData).count == pack.poses.count, "all bundled pose PNGs exist without duplicate content")
        expect(pack.poses.filter { $0.primaryCategory == .sleep }.allSatisfy { $0.category == .sleep && $0.locomotionType == .none }, "sleep semantics retain scheduler compatibility")
        expect(pack.poses.filter { $0.posture == .fallen }.allSatisfy { $0.category != .lie && $0.category != .sleep }, "fallen feedback is not scheduled as rest or sleep")
        expect(pack.animations.allSatisfy { $0.frames.isEmpty }, "pose pack has no implicit frame sequences")
        for pose in pack.poses {
            animator.showPose(pose)
            let initialName = animator.sprite.resourceName
            animator.advance(by: 40)
            expect(animator.sprite.resourceName == initialName, "still pose never advances to another image")
            expect(animator.sprite.image?.size == CGSize(width: 1024, height: 1024), "HD pose dimensions")
            let layout = PetSpriteLayout(container: CGSize(width: 180, height: 180), imageSize: animator.sprite.image!.size,
                                         footBaseline: pose.footBaseline, poseScale: pose.scale, offsetX: pose.offsetX, offsetY: pose.offsetY, alphaBounds:animator.sprite.alphaBounds)
            let foot = layout.center.y - layout.size.height / 2 + layout.size.height * layout.anchor.y
            expect(near(foot, 156 + pose.offsetY), "per-pose scaling keeps configured feet on the same line")
            expect(pose.duration(unitRandom: 0) >= 0.5 && pose.duration(unitRandom: 1) <= 30, "bounded pose dwell time")
            animator.setFacing(.left)
            expect(animator.mirrorScale == (pose.nativeFacing == .left ? 1 : -1), "pose-native orientation honored")
        }
        for i in 0..<100 {
            let next = animator.choosePose(in: [.idle], excluding: pack.defaultPose, unitRandom: Double(i)/100)
            expect(next != nil && next!.id != pack.defaultPose && next!.category == .idle, "idle pool avoids immediate repeat")
        }
        let before = animator.sprite
        animator.showPose(pack.poses[0])
        animator.advance(by: 0.06, animate: false)
        expect(animator.previousSprite != nil && animator.transitionProgress == 0.5, "regular pose crossfade retains old layer at midpoint")
        let frozenElapsed = animator.activityElapsed
        animator.advance(by: 0.06, animate: false)
        expect(animator.activityElapsed == frozenElapsed && animator.previousSprite == nil, "paused fade completes without advancing microanimation")
        expect(before.image != nil, "previous pose has content")

        var missingPack = pack
        missingPack.poses = [PetPose(id: "missing", imageName: "NotAnAsset", category: .sleep)]
        missingPack.defaultPose = "missing"
        let missing = PetAnimator(character: missingPack)
        missing.showPose(missingPack.poses[0])
        expect(missing.availablePoses.isEmpty && missing.sprite.image != nil && missing.sprite.resourceName == pack.assetName, "missing poses fall back to legacy PNG")
        expect(missing.choosePose(in: [.sleep]) == nil, "missing sleep is unavailable")

        // System images exercise categories absent from this batch; they are test fixtures only.
        var fixture = PetCharacter(assetName: NSImage.touchBarAddTemplateName)
        fixture.defaultPose = "neutral"
        fixture.poses = [
            .init(id: "neutral", imageName: NSImage.touchBarAddTemplateName, category: .idle),
            .init(id: "seated", imageName: NSImage.touchBarRemoveTemplateName, category: .sit, durationRange: 4...12, primaryCategory: .rest, posture: .sitting),
            .init(id: "lying", imageName: NSImage.touchBarRemoveTemplateName, category: .lie, durationRange: 5...15, primaryCategory: .rest, posture: .lying),
            .init(id: "asleep", imageName: NSImage.touchBarRemoveTemplateName, category: .sleep, durationRange: 10...30, preferredProgrammaticEffect: .slowBreathing, primaryCategory: .sleep, posture: .lying, emotion: .sleepy),
            .init(id: "clicked", imageName: NSImage.touchBarRemoveTemplateName, category: .interaction, durationRange: 0.5...1.2, allowMirroring: false, primaryCategory: .interaction, posture: .sitting, interactionRole: .clickReaction),
            .init(id: "moving", imageName: NSImage.touchBarRemoveTemplateName, category: .move,
                  primaryCategory: .locomotion, posture: .standing, locomotionType: .walk, movementDirection: .any),
            .init(id: "surprised", imageName: NSImage.touchBarRemoveTemplateName, category: .special, durationRange: 1...3)
        ]
        let suite = "com.nook.tests.poses.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let controller = PetWindowController(character: fixture, defaults: defaults)
        defer { controller.shutdown() }
        let panel = controller.panel
        controller.previewPose(in: .sit)
        let seatedOrigin = panel.frame.origin
        for _ in 0..<120 { controller.advance(by: 1.0/60) }
        expect(controller.animator.currentPose?.id == "seated" && panel.frame.origin == seatedOrigin, "manual sit holds without walking")
        controller.interact()
        expect(controller.animator.currentPose?.id == "clicked", "click prioritizes interaction pose")
        controller.previewPose(in: .sleep)
        controller.beginWalk(manual: true)
        expect(controller.animator.currentPose?.id == "clicked" && controller.animator.activity == .interaction, "interaction outranks manual rest and walk")
        for _ in 0..<200 { controller.advance(by: 1.0/60) }
        expect(controller.actionCategory == .idle, "interaction ends in idle after interrupting rest")
        controller.previewPose(in: .lie)
        expect(controller.actionCategory == .lie, "lie available")
        controller.previewPose(in: .sleep)
        let sleepOrigin = panel.frame.origin
        controller.beginBehavior(.turn)
        controller.beginWalk()
        for _ in 0..<120 { controller.advance(by: 1.0/60) }
        expect(controller.actionCategory == .sleep && panel.frame.origin == sleepOrigin && controller.animator.activity == .idle, "sleep prevents random walk and turn")
        controller.interact()
        for _ in 0..<200 { controller.advance(by: 1.0/60) }
        expect(controller.actionCategory == .idle && controller.animator.currentPose?.category == .idle, "click wakes sleeping pet into idle")
        controller.previewPose(in: .sleep)
        controller.setPaused(true)
        let pausedID = controller.animator.currentPose?.id
        let pausedTime = controller.animator.activityElapsed
        for _ in 0..<1800 { controller.advance(by: 1.0/60) }
        expect(controller.animator.currentPose?.id == pausedID && controller.animator.activityElapsed == pausedTime, "pause preserves sleeping pose and freezes scheduling")
        controller.pointerDown(at: CGPoint(x: 600,y: 300), time: 1)
        controller.pointerDragged(at: CGPoint(x: 560,y: 350), time: 1.1)
        controller.previewPose(in: .sit)
        expect(controller.animator.currentPose?.id == pausedID && controller.animator.activity == .drag, "drag priority rejects pose previews")
        controller.pointerUp(at: CGPoint(x: 560,y: 350), time: 1.5)
        for _ in 0..<50 { controller.advance(by: 1.0/60) }
        expect(!controller.physics.isActive && controller.activeSequenceID == .recovery, "paused drop keeps physical movement stopped")
        controller.setPaused(false)
        controller.beginIdle()
        for _ in 0..<80 { controller.advance(by: 1.0 / 60) }
        controller.beginWalk()
        expect(controller.animator.currentPose?.id == "moving" && controller.animator.activity == .walk, "move pose and native walk collaborate")
        controller.pointerDown(at: CGPoint(x: 600,y: 300), time: 2)
        controller.pointerDragged(at: CGPoint(x: 530,y: 350), time: 2.05)
        controller.pointerUp(at: CGPoint(x: 500,y: 380), time: 2.1)
        expect(controller.physics.isActive && controller.animator.activity == .throw && controller.panel === panel, "throw preserves panel identity")
        let thrownID = controller.animator.currentPose?.id
        controller.previewPose(in: .sleep)
        controller.interact()
        expect(controller.animator.currentPose?.id == thrownID && controller.animator.activity == .throw, "throw takes priority over interaction/manual pose")
        for _ in 0..<600 { controller.advance(by: 1.0/60) }
        expect(!controller.physics.isActive, "pose integration still settles throw")
        let menu = controller.contextMenu().item(withTitle: "动作")!.submenu!
        for category in [PetPoseCategory.idle,.sit,.lie,.sleep,.interaction,.special,.move] {
            expect(menu.item(withTitle: category.title)?.action != nil, "available category has Actions entry")
        }
        expect(menu.item(withTitle: "生气") == nil, "unavailable category omitted")
        let actual = PetWindowController(character: pack, defaults: defaults)
        defer { actual.shutdown() }
        let actualMenu = actual.contextMenu().item(withTitle: "动作")!.submenu!
        expect((actualMenu.item(withTitle: "睡觉") == nil) == actual.animator.poses(in: .sleep).isEmpty && (actualMenu.item(withTitle: "趴卧") == nil) == actual.animator.poses(in: .lie).isEmpty, "actual pack does not invent absent categories")
        var specialCount = 0
        for index in 0..<1000 {
            let choice = actual.chooseAutomaticBehavior(unitRandom: Double(index)/1000)
            expect((choice != .sleep || !actual.animator.poses(in: .sleep).isEmpty) && (choice != .lie || !actual.animator.poses(in: .lie).isEmpty), "automatic pool filters missing categories")
            if choice == .special { specialCount += 1 }
        }
        expect(specialCount >= 30 && specialCount <= 80, "special pool has low probability")
        actual.beginIdle()
        let idleID = actual.animator.currentPose?.id
        actual.setPaused(true)
        actual.interact()
        for _ in 0..<80 { actual.advance(by: 1.0/60) }
        expect(actual.animator.currentPose?.id == idleID, "interaction preserves paused pose after feedback")
        actual.setPaused(false)
        actual.beginIdle()
        actual.previewPose(in: .angry)
        for _ in 0..<240 { actual.advance(by: 1.0/60) }
        expect(actual.animator.currentPose?.category == .idle, "angry expires to idle")
        for category in PetPoseCategory.allCases where !actual.animator.poses(in: category).isEmpty {
            expect(actualMenu.item(withTitle: category.title)?.action != nil, "every loaded actual category has a menu action")
        }
        actual.previewPose(in: .sleep)
        let actualSleeping = actual.animator.currentPose?.id
        let actualSleepOrigin = actual.panel.frame.origin
        actual.beginBehavior(.turn)
        actual.beginWalk()
        for _ in 0..<120 { actual.advance(by: 1.0/60) }
        expect(actual.animator.currentPose?.id == actualSleeping && actual.panel.frame.origin == actualSleepOrigin, "actual sleeping PNG blocks automatic turn and walk")
        actual.interact()
        expect(actual.animator.currentPose?.category == .interaction && actual.animator.sprite.image != nil, "actual click loads a nonempty feedback PNG")
        for _ in 0..<200 { actual.advance(by: 1.0/60) }
        expect(actual.actionCategory == .idle && actual.animator.currentPose?.category == .idle, "actual sleep click wakes into a valid idle PNG")
        let actualPanel = actual.panel
        actual.pointerDown(at: CGPoint(x: 600, y: 300), time: 10)
        actual.pointerDragged(at: CGPoint(x: 560, y: 340), time: 10.1)
        expect(actual.animator.activity == .drag && actual.animator.sprite.image != nil, "actual pack remains visible during drag")
        actual.pointerUp(at: CGPoint(x: 500, y: 390), time: 10.2)
        expect(actual.physics.isActive && actual.animator.activity == .throw && actual.panel === actualPanel, "actual pack throw reuses the same panel")
        for _ in 0..<600 { actual.advance(by: 1.0/60) }
        expect(!actual.physics.isActive && actual.animator.sprite.image != nil, "actual pack settles after gravity and collision without a blank pose")
        print("PASS pose packs, static dwell, weights, calibration, fades, fallbacks, rest/sleep/wake, priority and menu")
    }

    static func testLocomotion() {
        let beforeChecks = checks
        for direction in PetMovementDirection.compass {
            expect(PetMovementDirection.resolved(velocity: direction.unitVector) == direction, "8-way sector center")
            expect(direction.horizontallyMirrored.horizontallyMirrored == direction, "mirror is an involution")
            let angle = direction.angle!
            let inside = angle + .pi / 8 - 0.0001
            let outside = angle + .pi / 8 + 0.0001
            expect(PetMovementDirection.resolved(velocity: CGVector(dx: cos(inside), dy: sin(inside))) == direction, "sector edge inside")
            let next = PetMovementDirection.compass[(PetMovementDirection.compass.firstIndex(of: direction)! + 1) % 8]
            expect(PetMovementDirection.resolved(velocity: CGVector(dx: cos(outside), dy: sin(outside))) == next, "sector edge outside with wrap")
        }
        expect(PetMovementDirection.resolved(velocity: .zero, previous: .up) == .none, "zero velocity has no direction")
        expect(PetMovementDirection.resolved(velocity: CGVector(dx: CGFloat.nan, dy: 1)) == .none, "invalid velocity is rejected")
        func vector(_ degrees: CGFloat) -> CGVector { let a = degrees * .pi / 180; return CGVector(dx: cos(a), dy: sin(a)) }
        expect(PetMovementDirection.resolved(velocity: vector(29.9), previous: .right) == .right, "hysteresis retains current sector below 30 degrees")
        expect(PetMovementDirection.resolved(velocity: vector(30.1), previous: .right) == .upRight, "hysteresis changes after margin")
        expect(PetMovementDirection.resolved(velocity: vector(16), previous: .upRight) == .upRight, "hysteresis prevents boundary chatter on return")
        expect(PetMovementDirection.resolved(velocity: vector(14), previous: .upRight) == .right, "hysteresis returns after lower margin")
        expect(PetMovementDirection.resolved(velocity: vector(-179), previous: .left) == .left, "hysteresis wraps through minus pi")
        expect(PetMovementDirection.up.horizontallyMirrored == .up && PetMovementDirection.down.horizontallyMirrored == .down, "horizontal mirror never flips up/down")

        let image = NSImage.touchBarAddTemplateName
        let neutral = PetPose(id: "neutral", imageName: image, category: .idle, primaryCategory: .neutral, posture: .standing)
        func moving(_ id: String, _ direction: PetMovementDirection, _ mirror: Bool = true) -> PetPose {
            PetPose(id: id, imageName: image, category: .move, allowMirroring: mirror,
                    primaryCategory: .locomotion, posture: .standing, locomotionType: .walk, movementDirection: direction)
        }
        let left = moving("left", .left), right = moving("right", .right), any = moving("any", .any)
        let select: ([PetPose], PetMovementDirection) -> PetLocomotionMatch = {
            PetLocomotionPoseSelector.select(from: $0, defaultPose: neutral, type: .walk, direction: $1, unitRandom: 0)
        }
        expect(select([left,right], .right).reason == .exact && select([left,right], .right).pose?.id == "right", "exact beats mirrored match")
        expect(select([left], .right).reason == .mirrored && select([left], .right).mirrored, "horizontal mirror matches the actual vector")
        expect(select([moving("fixed", .left, false)], .right).reason == .neutral, "nonmirrorable opposite cannot be selected")
        expect(select([moving("diagonal", .upRight),any], .up).reason == .adjacent, "nearby same-type direction precedes any")
        expect(select([moving("opposite", .up)], .down).reason == .neutral, "mirror and adjacent stages never invert up/down")
        expect(select([any,moving("generic", .none)], .upLeft).reason == .anyDirection, "any precedes unknown direction")
        expect(select([moving("generic", .none)], .down).reason == .generic, "same-type unknown direction fallback")
        expect(select([], .up).pose?.id == neutral.id && select([], .up).reason == .neutral, "neutral fallback retains content")
        var airborne = moving("airborne", .left); airborne.primaryCategory = .airborne; airborne.posture = .airborne; airborne.locomotionType = .run
        expect(PetLocomotionPoseSelector.select(from: [airborne], defaultPose: neutral, type: .run, direction: .left).reason == .neutral, "airborne run is excluded from sustained travel")
        expect(PetLocomotionPoseSelector.select(from: [left], defaultPose: neutral, type: .run, direction: .left).reason == .neutral, "type mismatch cannot use walk as run")
        var strict = moving("strict", .downLeft); strict.directionMatchToleranceDegrees = 0
        expect(select([strict,any], .left).reason == .anyDirection, "strict perspective pose opts out of adjacent approximation")
        var fixture = PetCharacter(assetName: image); fixture.poses = [left,neutral]; fixture.defaultPose = neutral.id
        let animator = PetAnimator(character: fixture)
        animator.showPose(left, mirrored: true)
        animator.setFacing(.left)
        expect(animator.mirrorScale == -1, "explicit matching mirror is independent of facing")
        animator.showPose(left, mirrored: false)
        expect(animator.mirrorScale == 1 && animator.previousSprite?.mirrorOverride == true, "each crossfade layer retains its own mirror decision")

        let visible = CGRect(x: -700, y: -200, width: 1200, height: 1000)
        let size = CGSize(width: 180, height: 180)
        let bounds = PetScreenBounds(visibleFrame: visible, windowSize: size, safeInset: 20)
        expect(bounds.originRange == CGRect(x: -680, y: -180, width: 980, height: 780), "safe inset includes complete panel dimensions")
        let center = CGPoint(x: bounds.originRange.midX, y: bounds.originRange.midY)
        var seed: UInt64 = 1234
        func random() -> Double { seed = seed &* 6364136223846793005 &+ 1; return Double(seed >> 11) / 9007199254740992 }
        for index in 0..<200 {
            let origin = index % 2 == 0 ? center : CGPoint(x: bounds.originRange.maxX, y: bounds.originRange.minY)
            let target = PetLocomotion.nearbyTarget(from: origin, within: bounds, random: random)!
            let length = hypot(target.x-origin.x,target.y-origin.y)
            expect(target == bounds.clamped(target), "generated target is safe")
            expect(length >= 179.99 && length <= 600.01, "target minimum and maximum distance")
        }
        let tiny = PetScreenBounds(visibleFrame: CGRect(x: 0,y: 0,width: 190,height: 190), windowSize: size, safeInset: 20)
        expect(tiny.originRange.width == 0 && PetLocomotion.nearbyTarget(from: .zero, within: tiny) == nil, "tiny work area safely declines movement")
        expect(PetLocomotion.nearbyTarget(from: CGPoint(x: CGFloat.nan,y: 0), within: bounds) == nil, "invalid target origin rejected")
        for direction in PetMovementDirection.compass {
            let target = PetLocomotion.directedTarget(from: center, direction: direction, within: bounds)!
            var motion = PetLocomotion()
            expect(motion.start(from: center, target: target, speed: 40, type: .walk, within: bounds), "start directed plan")
            expect(motion.direction == direction && near(hypot(motion.velocity.dx,motion.velocity.dy),40), "target first resolves correct normalized velocity")
            for _ in 0..<180 { _ = motion.advance(by: 1.0/60, within: bounds) }
            expect(!motion.isActive && motion.velocity == .zero && motion.targetPoint == nil, "arrival clears target and autonomous velocity")
            expect(near(motion.position.x,target.x) && near(motion.position.y,target.y), "arrival reaches target without overshoot")
        }
        var timeout = PetLocomotion()
        _ = timeout.start(from: center, target: CGPoint(x: center.x+400,y:center.y), speed: 24, type: .walk, within: bounds)
        for _ in 0..<1100 { _ = timeout.advance(by: 1.0/60, within: bounds) }
        expect(!timeout.isActive && near(timeout.position.x-center.x,400), "long segment reaches a target beyond the old five-second cap")
        var clamp = PetLocomotion()
        _ = clamp.start(from: center, target: CGPoint(x:10000,y:10000), speed: 60, type: .run, within: bounds)
        expect(clamp.targetPoint == bounds.clamped(CGPoint(x:10000,y:10000)), "target clamped on start")
        let shrunk = PetScreenBounds(visibleFrame: CGRect(x:center.x,y:center.y,width:180,height:180), windowSize:size)
        expect(clamp.advance(by: 0.05, within: shrunk) && !clamp.isActive, "screen geometry changes stop the segment safely")

        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        var pack = CharacterCatalog.initial; pack.resourceDirectory = root.appendingPathComponent(".build/Nook.app/Contents/Resources")
        let loaded = PetAnimator(character: pack)
        for direction in PetMovementDirection.compass {
            let match = PetLocomotionPoseSelector.select(from: loaded.availablePoses, defaultPose: loaded.defaultPose, type: .walk, direction: direction)
            switch direction {
            case .left, .right:
                expect(match.pose?.sourceName == "run_01.png" && match.mirrored == (direction == .right), "side walk exact left / horizontal mirror right")
            case .up, .down:
                expect(match.pose?.sourceName == "walk_02.png" && !match.mirrored && match.reason == .exact, "up/down reuse the same still without flipping")
            default:
                expect(match.reason == .adjacent && ["run_01.png", "walk_02.png"].contains(match.pose?.sourceName ?? ""), "diagonals approximate approved axial walk art")
            }
            expect(match.pose?.primaryCategory != .airborne, "airborne excluded in all eight directions")
        }
        let suite = "com.nook.tests.locomotion.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        let controller = PetWindowController(character:pack,defaults:defaults)
        defer { controller.shutdown() }
        let frame = controller.panel.screen?.visibleFrame ?? NSScreen.main!.visibleFrame
        let safe = PetScreenBounds(visibleFrame:frame,windowSize:size,safeInset:20)
        let origin = CGPoint(x:safe.originRange.midX,y:safe.originRange.midY)
        for direction in PetMovementDirection.compass {
            controller.panel.setFrameOrigin(origin);controller.beginIdle()
            let menuItem = controller.contextMenu().item(withTitle:"进阶")!.submenu!.item(withTitle:"八向行走")!.submenu!.item(withTitle:direction.menuTitle)!
            expect(menuItem.isEnabled && NSApplication.shared.sendAction(menuItem.action!,to:menuItem.target,from:menuItem), "actual directional menu dispatches the production pipeline")
            let target = controller.locomotion.targetPoint!
            expect(controller.locomotion.direction == direction && controller.physics.velocity == .zero, "autonomous and physics velocities remain separate")
            for _ in 0..<1200 { if !controller.locomotion.isActive { break }; controller.advance(by:1.0/60) }
            expect(!controller.locomotion.isActive && controller.animator.activity != .walk && controller.activeSequenceID == .walk, "locomotion completion starts a real settling follow-up")
            expect(hypot(controller.locomotion.position.x-target.x,controller.locomotion.position.y-target.y) <= 1.5, "actual panel arrived at the correct target")
            for _ in 0..<1000 { if !controller.sequencePlayer.isActive { break }; controller.advance(by:1.0/60) }
            expect(controller.actionCategory == .idle && controller.animator.currentPose?.primaryCategory != .locomotion, "settling follow-up ends in quiet rest without move pose")
            expect(frame.contains(controller.animator.visibleRect(in:size).offsetBy(dx:controller.panel.frame.minX,dy:controller.panel.frame.minY)), "visible silhouette remains inside visibleFrame")
        }
        controller.panel.setFrameOrigin(origin);controller.beginIdle()
        expect(controller.beginLocomotion(type:.run,direction:.up,manual:true,speedUnit:0.5), "run pipeline starts")
        expect(near(hypot(controller.locomotion.velocity.dx,controller.locomotion.velocity.dy),77.5) && controller.locomotionMatch?.reason == .anyDirection && controller.animator.currentPose?.sourceName == "jump_03.png", "run uses crying-run semantics and distinct speed without airborne art")
        let retainedID = controller.animator.currentPose?.id
        controller.setPaused(true)
        for _ in 0..<400 {controller.advance(by:1.0/60)}
        expect(!controller.locomotion.isActive && controller.locomotion.targetPoint == nil && controller.animator.currentPose?.id == retainedID, "pause clears travel but preserves pose")
        expect(!controller.beginLocomotion(direction:.up,manual:true), "paused cannot generate new travel")
        controller.setPaused(false)
        controller.previewPose(in:.sleep)
        expect(!controller.beginLocomotion(direction:.up,manual:true), "sleep blocks manual and automatic travel")
        expect(controller.contextMenu().item(withTitle:"行走")?.isEnabled == false && controller.contextMenu().item(withTitle:"跑动")?.isEnabled == false, "sleep disables both top-level travel menu items")
        controller.interact(); for _ in 0..<200 {controller.advance(by:1.0/60)}
        expect(controller.actionCategory == .idle, "sleep click still wakes")
        controller.previewPose(in:.lie)
        expect(!controller.beginLocomotion(direction:.up,manual:true), "rest must end before travel")
        controller.panel.setFrameOrigin(origin);controller.beginIdle()
        expect(controller.beginLocomotion(direction:.upRight,manual:true), "travel before drag")
        controller.pointerDown(at:CGPoint(x:600,y:400),time:20)
        expect(!controller.locomotion.isActive && controller.locomotion.targetPoint == nil, "mouse down immediately clears autonomous control")
        controller.pointerDragged(at:CGPoint(x:560,y:440),time:20.05)
        controller.pointerUp(at:CGPoint(x:510,y:480),time:20.1)
        expect(controller.physics.isActive && controller.locomotion.velocity == .zero, "throw owns movement with no autonomous velocity")
        expect(!controller.beginLocomotion(direction:.up,manual:true), "physics rejects locomotion")
        for _ in 0..<1200 {controller.advance(by:1.0/60);if !controller.physics.isActive {break}}
        expect(!controller.physics.isActive && controller.recoveryCooldown > 0, "physics finish begins recovery cooldown")
        expect(!controller.beginLocomotion(manual:true), "cooldown blocks immediate travel")
        for _ in 0..<900 {if !controller.sequencePlayer.isActive {break};controller.advance(by:1.0/60)}
        expect(controller.recoveryCooldown == 0 && controller.beginLocomotion(manual:true), "travel allowed after chosen Lie endpoint finishes")
        print("PASS 2D locomotion: \(checks-beforeChecks) assertions for directions, hysteresis, matching, targets, integration and priority")
    }

    static func testArtSemantics() {
        let before = checks
        let poses = CharacterCatalog.initial.poses
        expect(CharacterCatalog.initial.behaviorSequences.first { $0.id == .run }?.weight == 0, "crying run remains manual / contextual, not random roaming")
        expect(poses.count == 45, "final artwork registers 45 retained poses")
        let retired = ["idle_03.png", "walk_03.png", "walk_04.png"]
        expect(!poses.contains { retired.contains($0.sourceName) }, "confirmed-retired poses cannot be selected")
        let queries: [PetPoseQuery] = [.neutral,.sit,.lieAwake,.sleep,.drowsy,.interaction,.surprised,.annoyed,.angry,.shout,.prepare,.hop,.dive,.flight,.landingRest,.fallen,.back,.look,.bored,.settle]
        for name in ["misc_01.png", "lie_05.png"] {
            let bound = poses.first { $0.sourceName == name }!
            expect(bound.posture == .restrained && bound.category == .misc, "bound still remains a separate manual-only pose")
            for query in queries { expect(!query.matches(bound), "bound pose excluded from production semantic query: \(query)") }
        }
        let combat = poses.first { $0.sourceName == "walk_01.png" }!
        expect(PetPoseQuery.angry.matches(combat) && combat.locomotionType == .none, "battle stance belongs to angry, not travel")
        let crying = poses.first { $0.sourceName == "jump_03.png" }!
        expect(crying.primaryCategory == .locomotion && crying.locomotionType == .run && crying.interactionRole == .none, "crying run is not airborne / drag reaction")
        expect(!PetPoseQuery.hop.matches(crying) && !PetPoseQuery.flight.matches(crying), "crying run excluded from jump and flight")
        let vertical = poses.first { $0.sourceName == "walk_02.png" }!
        expect(vertical.matchingDirections == [.up,.down] && !PetPoseQuery.hop.matches(vertical), "vertical walk is one still with two supported directions")
        let horizontal = poses.first { $0.sourceName == "run_01.png" }!
        expect(near(CGFloat(horizontal.footBaseline), 808.0/1024) && near(CGFloat(crying.footBaseline),769.0/1024), "ground-travel baselines follow visible contact")
        expect(poses.contains { PetPoseQuery.landingRest.matches($0) }, "normal rest pose exists for landing fallback")
        expect(poses.filter { PetPoseQuery.back.matches($0) }.allSatisfy(\.isFullBody), "automatic back-facing uses seated full body, not bust")
        for direction in PetMovementDirection.compass {
            for type: PetLocomotionType in [.walk,.run] {
                let match = PetLocomotionPoseSelector.select(from: poses,defaultPose: nil,type:type,direction:direction,unitRandom:0)
                expect(match.pose?.primaryCategory == .locomotion && match.pose?.posture != .restrained && match.pose?.sourceName != "walk_01.png", "all movement directions exclude battle / restrained / retired art")
            }
        }
        print("PASS finalized artwork semantics: \(checks-before) assertions")
    }

    static func testThrowLandingAndRhythm() {
        let before = checks
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        var pack = CharacterCatalog.initial
        pack.resourceDirectory = root.appendingPathComponent(".build/Nook.app/Contents/Resources")
        let suite = "com.nook.tests.throwrhythm.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var unit = 0.5
        let c = PetWindowController(character: pack, defaults: defaults, randomUnit: { unit })
        defer { c.shutdown() }
        let range = PetScreenBounds(visibleFrame: NSScreen.main!.visibleFrame, windowSize: c.panel.frame.size).originRange
        func tick(_ seconds: Double) { for _ in 0..<Int(seconds*120) { c.advance(by: 1.0/120) } }
        func release(_ origin: CGPoint, _ velocity: CGVector, _ time: Double = 100) {
            c.panel.setFrameOrigin(origin); c.beginIdle()
            let start = CGPoint(x: range.midX, y: range.midY)
            c.pointerDown(at: start, time: time)
            c.pointerDragged(at: CGPoint(x:start.x+velocity.dx*0.025,y:start.y+velocity.dy*0.025),time:time+0.025)
            c.pointerUp(at: CGPoint(x:start.x+velocity.dx*0.05,y:start.y+velocity.dy*0.05),time:time+0.05)
            expect(c.physicsSource == .userThrow && c.throwPhase == .airborne, "release starts independent user-throw presentation")
            expect(c.physics.velocity.dx * velocity.dx > 0, "visual inversion never reverses the release trajectory")
            expect(c.animator.sprite.mirrorOverride == (velocity.dx > 0), "flight mapping is inverted only for user throws")
        }
        func untilSettled() {
            for _ in 0..<1800 { if !c.physics.isActive { break }; c.advance(by: 1.0/120) }
            expect(!c.physics.isActive && c.throwPhase == .settled, "throw reaches physically settled state")
        }
        var phases: Set<PetPhysics.MotionPhase> = []
        for (x,y,vx,vy) in [(range.midX,range.minY+10,350.0,0.0),
                            (range.midX,range.minY+350,900.0,-500.0),
                            (range.maxX-150,range.minY+20,1100.0,-300.0)] {
            release(CGPoint(x:x,y:y),CGVector(dx:vx,dy:vy))
            var locked: String?, feedbackElapsed = 0.0, groundedSamples = 0
            for _ in 0..<1800 {
                if !c.physics.isActive { break }
                c.advance(by:1.0/120)
                if let phase = c.throwPhase { phases.insert(phase) }
                if c.physics.isActive, let id = c.lockedLandingPoseID {
                    if locked == nil { locked=id }
                    expect(id == locked && c.animator.currentPose?.id == locked, "first ground pose stays locked across every bounce / slide / wall tick")
                    expect(c.landingFeedbackCount == 1 && c.animator.activity == .landing, "contact feedback fires once, never restores flight")
                    expect(c.animator.activityElapsed >= feedbackElapsed, "landing squash phase never restarts")
                    feedbackElapsed = c.animator.activityElapsed
                    groundedSamples += 1
                }
            }
            expect(groundedSamples > 0 && locked != nil, "low / high / near-wall throws have a real contact hold")
            expect(c.throwPhase == .settled && c.throwRecoveryCount == 1, "one endpoint recovery per throw")
            let heavy = c.throwLandingStrength == .heavy
            expect(c.sequencePlayer.sequence?.steps.count == (heavy ? 2 : 1), "throw endpoint uses strength-specific short recovery")
            expect(heavy ? pack.throwRecoveryPoseIDs.contains(c.animator.currentPose?.id ?? "") : c.animator.currentPose?.posture != .fallen, "only heavy throws choose one normal Lie endpoint")
            tick(5)
            expect(c.animator.currentPose?.posture != .lying && c.throwRecoveryCount == 1, "throw recovery stands or sits explicitly, never adds ordinary Lie dwell")
        }
        expect(phases.contains(.rebound) && phases.contains(.groundSlide) && phases.contains(.settled), "physical phases distinguish bounce, slide and stop")
        var endpoints: Set<String> = []
        for value in [0.1,0.35,0.6,0.85] {
            unit = value
            release(CGPoint(x:range.midX,y:range.minY+300),CGVector(dx:-450,dy:-200))
            untilSettled(); endpoints.insert(c.animator.currentPose!.id)
        }
        expect(endpoints == Set(pack.throwRecoveryPoseIDs), "all four configured endpoints are reachable, including interaction-class Lie06")
        unit = 0.5
        release(CGPoint(x:range.midX,y:range.minY+150),CGVector(dx:900,dy:-250))
        for _ in 0..<900 { if c.lockedLandingPoseID != nil { break }; c.advance(by:1.0/120) }
        let frozenID=c.animator.currentPose?.id, frozenPoint=c.physics.position, frozenVelocity=c.physics.velocity
        let frozenElapsed=c.animator.activityElapsed, frozenTransition=c.animator.transitionProgress
        c.setPaused(true);tick(10)
        expect(c.physics.isActive && c.physics.position == frozenPoint && c.physics.velocity == frozenVelocity, "Pause freezes current user-throw physics without cancelling")
        expect(c.animator.currentPose?.id == frozenID && c.animator.activityElapsed == frozenElapsed && c.animator.transitionProgress == frozenTransition, "Pause freezes landing pose, squash and crossfade")
        c.setPaused(false);untilSettled()
        expect(c.throwRecoveryCount == 1, "Resume continues to exactly one recovery")
        let frozenRest=c.animator.currentPose?.id, remaining=c.sequencePlayer.remaining
        c.setPaused(true);tick(10)
        expect(c.sequencePlayer.remaining == remaining && c.animator.currentPose?.id == frozenRest, "Pause also freezes post-settlement dwell")
        c.setPaused(false)
        c.pointerDown(at:CGPoint(x:500,y:400),time:200)
        expect(c.throwPhase == nil && c.lockedLandingPoseID == nil && !c.sequencePlayer.isActive, "drag start clears settled sequence and throw lock")
        c.pointerDragged(at:CGPoint(x:520,y:420),time:200.1)
        c.pointerUp(at:CGPoint(x:520,y:420),time:200.5)
        expect(c.throwPhase == nil && (c.sequencePlayer.trigger == .drop || c.wallClimb?.isPlaced == true), "gentle drop uses ordinary placement or intentional edge hang, never throw recovery")
        release(CGPoint(x:range.midX,y:range.minY+150),CGVector(dx:-700,dy:300),210)
        let token=c.sequencePlayer.generation
        c.resetPosition();tick(1)
        expect(c.throwPhase == nil && c.lockedLandingPoseID == nil && !c.physics.isActive && c.sequencePlayer.generation != token, "Reset cancels the old lock and generation")
        release(CGPoint(x:range.midX,y:range.minY+100),CGVector(dx:800,dy:-300),220)
        for _ in 0..<900 { if c.lockedLandingPoseID != nil { break }; c.advance(by:1.0/120) }
        expect(c.lockedLandingPoseID != nil, "contact established before replacement throw")
        release(CGPoint(x:range.midX,y:range.minY+200),CGVector(dx:-650,dy:200),230)
        expect(c.lockedLandingPoseID == nil && c.landingFeedbackCount == 0 && c.throwRecoveryCount == 0, "new throw starts fresh rather than inheriting contact / recovery")
        untilSettled()
        var missing=pack;missing.throwRecoveryPoseIDs=["missing", "interaction_flattened_01", "sleep_curled_01"]
        let fallback=PetWindowController(character:missing,defaults:defaults,randomUnit:{0.5})
        defer {fallback.shutdown()}
        fallback.panel.setFrameOrigin(CGPoint(x:range.midX,y:range.minY+80))
        fallback.pointerDown(at:CGPoint(x:500,y:400),time:300)
        fallback.pointerDragged(at:CGPoint(x:525,y:390),time:300.05)
        fallback.pointerUp(at:CGPoint(x:550,y:380),time:300.1)
        for _ in 0..<1800 { if !fallback.physics.isActive { break }; fallback.advance(by:1.0/120) }
        expect(fallback.animator.currentPose?.posture != .restrained && fallback.animator.currentPose?.primaryCategory != .sleep && fallback.animator.sprite.image != nil, "invalid / missing endpoint IDs use a safe loaded fallback")

        c.beginIdle()
        expect(c.poseDwellRemaining == 32.5, "idle dwell samples the injected midpoint")
        let idle=c.animator.currentPose?.id
        tick(20)
        expect(c.animator.currentPose?.id == idle && !c.sequencePlayer.isActive, "decision intervals cannot override minimum idle pose dwell")
        for (id,low,high) in [(PetSequenceID.sit,18.0,35.0),(.lie,25.0,50.0),(.look,12.0,24.0),(.bored,20.0,40.0)] {
            c.beginIdle();expect(c.startSequence(id,trigger:.manual,durationUnit:0), "deterministic manual daily sequence starts")
            expect(c.sequencePlayer.remaining == low, "daily sequence uses semantic lower duration")
            c.beginIdle();c.startSequence(id,trigger:.manual,durationUnit:1)
            expect(c.sequencePlayer.remaining == high, "daily sequence has a distinct sampled upper duration")
        }
        unit=0.5;c.beginIdle();c.startSequence(.sit,trigger:.manual,durationUnit:0)
        let seated=c.animator.currentPose?.id;tick(18.1)
        expect(c.activeSequenceID == nil && c.animator.currentPose?.id == seated && c.poseDwellRemaining > 17, "sequence completion retains quiet sit pose instead of forcing another idle image")
        c.previewPose(in:.sit);let manual=c.animator.currentPose?.id;tick(17)
        expect(c.animator.currentPose?.id == manual && c.isManualAction, "manual Actions follows the same long sit dwell")
        c.beginIdle();c.startSequence(.sleep,trigger:.manual,durationUnit:0);tick(8.1)
        expect(c.actionCategory == .sleep && c.sequencePlayer.remaining > 67 && c.sequencePlayer.remaining <= 67.5, "sleep uses long independently sampled hold")
        c.interact();expect(c.activeSequenceID == .clickWake && c.animator.activity == .interaction, "long sleep remains immediately click interruptible")
        c.beginIdle();c.startSequence(.look,trigger:.manual,durationUnit:0)
        let cancelled=c.sequencePlayer.generation;c.pointerDown(at:CGPoint(x:500,y:400),time:400)
        var cancelledPlayer = c.sequencePlayer
        expect(c.sequencePlayer.generation != cancelled && !cancelledPlayer.next(token:cancelled), "long dwell cancellation rejects obsolete token")
        c.pointerUp(at:CGPoint(x:500,y:400),time:400.1);c.beginIdle()
        c.setPaused(true);let pauseDwell=c.poseDwellRemaining;tick(20)
        expect(c.poseDwellRemaining == pauseDwell && !c.sequencePlayer.isActive, "Pause freezes quiet scheduling")
        c.setPaused(false);expect(c.poseDwellRemaining >= 20 && c.updateTimerCount == 0, "Resume re-establishes quiet grace without an extra timer")
        for range in [PetBehaviorTiming.idle,PetBehaviorTiming.sit,PetBehaviorTiming.lie,PetBehaviorTiming.sleep] {
            expect(PetBehaviorTiming.sample(range,unit:0) == range.lowerBound && PetBehaviorTiming.sample(range,unit:1) == range.upperBound, "duration sampling reaches defined bounds")
        }
        expect(PetBehaviorTiming.sleep.lowerBound > PetBehaviorTiming.sit.upperBound && PetBehaviorTiming.idle.lowerBound > 1.2, "sleep / daily / interaction holds have semantic separation")
        print("PASS throw landing and rhythm: \(checks-before) assertions for locked contact, physical phases, endpoints, interruption, pause and deterministic dwell")
    }

    static func testClickFleeAndMovementScale() {
        let before = checks
        let root = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
        var pack = CharacterCatalog.initial
        pack.resourceDirectory = root.appendingPathComponent(".build/Nook.app/Contents/Resources")
        let defaults = UserDefaults(suiteName:"com.nook.tests.click-flee")!
        defaults.removePersistentDomain(forName:"com.nook.tests.click-flee")
        let c = PetWindowController(character:pack,defaults:defaults,randomUnit:{0.5})
        let screen = NSScreen.main!.visibleFrame
        var inputTime: Double = 1
        func click(_ x: CGFloat) {
            inputTime += 1
            let point = CGPoint(x:x,y:c.panel.frame.midY)
            c.pointerDown(at:point,time:inputTime)
            c.pointerUp(at:point,time:inputTime+0.1)
        }
        func reset() {
            c.setPaused(false); c.resetPosition()
            c.panel.setFrameOrigin(CGPoint(x:screen.midX-90,y:screen.midY-90))
            c.beginIdle()
        }
        func advance(_ seconds:Double) { for _ in 0..<Int(seconds*60) { c.advance(by:1.0/60) } }
        reset()
        for _ in 0..<4 { click(c.panel.frame.midX) }
        expect(c.activeSequenceID == .angry && c.rhythm.isCooling(.angry),"four real pointer clicks enter anger with cooldown")
        let angryToken = c.sequencePlayer.generation
        click(c.panel.frame.minX+20)
        expect(c.activeSequenceID == .flee && c.locomotion.isActive,"fifth effective click escapes despite anger cooldown and mouseDown cancellation")
        expect(c.animator.currentPose?.sourceName == "jump_03.png" && c.locomotion.velocity.dx > 0,"left click runs right using crying Pose")
        expect(c.sequencePlayer.generation != angryToken && !c.physics.isActive,"escape cancels anger and owns movement")
        let token = c.sequencePlayer.generation, target = c.locomotion.targetPoint, remaining=c.locomotion.remaining
        for _ in 0..<3 { click(c.panel.frame.midX) }
        expect(c.sequencePlayer.generation == token && c.locomotion.targetPoint == target && c.locomotion.remaining == remaining,"duplicate clicks do not restart or stack escape")
        advance(0.5); c.setPaused(true)
        let point=c.panel.frame.origin, elapsed=c.animator.activityElapsed, stepRemaining=c.sequencePlayer.remaining
        advance(3)
        expect(c.locomotion.isActive && c.panel.frame.origin == point && c.sequencePlayer.remaining == stepRemaining && c.animator.activityElapsed == elapsed,"Pause freezes escape movement and sequence/presentation")
        c.setPaused(false); advance(0.5)
        expect(c.panel.frame.origin != point && c.activeSequenceID == .flee,"Resume continues original escape")
        advance(5)
        expect(!c.locomotion.isActive && c.activeSequenceID == .flee && c.sequencePlayer.index > 0,"arrival goes through same escape recovery")
        let recoveryToken = c.sequencePlayer.generation
        click(c.panel.frame.midX)
        expect(c.sequencePlayer.generation == recoveryToken,"recovery also ignores repeat clicks")
        advance(12)
        expect(c.activeSequenceID == nil && c.actionCategory == .idle && c.animator.currentPose?.locomotionType != .run,"escape gradually returns to ordinary quiet activity")
        let definition=PetBehaviorSequence.defaults.first { $0.id == .flee }!
        expect(c.rhythm.weight(for:definition,state:.idle) == 0 && pack.behaviorSequences.first { $0.id == .run }!.weight == 0,"escape/run remain unavailable to automatic random choice")

        reset(); c.startSequence(.angry,trigger:.manual); click(c.panel.frame.maxX-20)
        expect(c.locomotion.velocity.dx < 0,"right click runs left")
        reset(); c.panel.setFrameOrigin(CGPoint(x:screen.maxX-160,y:screen.midY-90))
        c.startSequence(.angry,trigger:.manual); click(c.panel.frame.minX+20)
        expect(c.locomotion.velocity.dx < 0,"near right wall chooses viable left despite preferred right")
        reset(); c.panel.setFrameOrigin(CGPoint(x:screen.minX-20,y:screen.midY-90))
        c.startSequence(.angry,trigger:.manual); click(c.panel.frame.maxX-20)
        expect(c.locomotion.velocity.dx > 0,"near left wall chooses viable right despite preferred left")

        reset(); c.startSequence(.angry,trigger:.manual); click(c.panel.frame.minX+20)
        let dragStart=CGPoint(x:c.panel.frame.midX,y:c.panel.frame.midY)
        c.pointerDown(at:dragStart,time:100)
        expect(c.activeSequenceID == .flee,"mouseDown alone retains escape for click/drag discrimination")
        c.pointerDragged(at:CGPoint(x:dragStart.x+30,y:dragStart.y+10),time:100.2)
        expect(c.activeSequenceID == nil && !c.locomotion.isActive && c.animator.activity == .drag,"drag threshold immediately interrupts escape")
        c.pointerUp(at:CGPoint(x:dragStart.x+30,y:dragStart.y+10),time:101)
        advance(2)
        expect(c.activeSequenceID != .flee,"drop cannot resurrect canceled escape")
        reset(); c.startSequence(.angry,trigger:.manual); click(c.panel.frame.midX)
        c.setPaused(true); c.resetPosition(); c.setPaused(false); advance(1)
        expect(c.activeSequenceID != .flee && !c.locomotion.isActive,"paused Reset clears escape")
        reset(); c.previewPose(in:.sleep); click(c.panel.frame.midX)
        expect(c.activeSequenceID == .clickWake && !c.locomotion.isActive,"sleep click wakes instead of crying run")
        advance(4)
        expect(c.actionCategory == .idle,"wake returns normally")
        reset(); c.startSequence(.angry,trigger:.manual); advance(1); c.setPaused(true); click(c.panel.frame.minX+20)
        expect(c.activeSequenceID == .flee && !c.locomotion.isActive,"angry click while paused queues escape without moving")
        c.setPaused(false)
        expect(c.locomotion.isActive && c.activeSequenceID == .flee,"queued escape starts once on Resume")

        let edgeEscape=PetWindowController(character:pack,defaults:UserDefaults(suiteName:"com.nook.tests.flee-edge")!,randomUnit:{0})
        edgeEscape.panel.setFrameOrigin(CGPoint(x:screen.maxX-340,y:screen.midY-90))
        edgeEscape.startSequence(.angry,trigger:.manual)
        edgeEscape.interact(at:CGPoint(x:edgeEscape.panel.frame.minX+20,y:edgeEscape.panel.frame.midY))
        for _ in 0..<600 { if !edgeEscape.locomotion.isActive { break }; edgeEscape.advance(by:1.0/60) }
        expect(edgeEscape.activeSequenceID == .flee && edgeEscape.sequencePlayer.index == 0 && edgeEscape.wallClimb?.isCrying == true,"crying run at wall continues same sequence into crying climb")
        expect(edgeEscape.animator.currentPose?.sourceName == "jump_03.png" && edgeEscape.animator.wallRotation != 0,"cry climb retains crying image and changes vertical direction")
        let climbToken = edgeEscape.sequencePlayer.generation
        for _ in 0..<1200 { if edgeEscape.wallClimb?.phase == .holding { break }; edgeEscape.advance(by:1.0/60) }
        expect(edgeEscape.wallClimb?.phase == .holding && edgeEscape.animator.currentPose?.id == pack.wallClimbPoseID,"climb changes to provisional low pose and hangs at wall")
        let hangingOrigin = edgeEscape.panel.frame.origin, hangingRemaining = edgeEscape.wallClimb!.remaining
        edgeEscape.interact(at:edgeEscape.panel.frame.origin)
        expect(edgeEscape.sequencePlayer.generation == climbToken,"click while hanging cannot stack or restart escape")
        edgeEscape.setPaused(true)
        for _ in 0..<180 { edgeEscape.advance(by:1.0/60) }
        expect(edgeEscape.panel.frame.origin == hangingOrigin && edgeEscape.wallClimb?.remaining == hangingRemaining,"Pause freezes hang position and duration")
        edgeEscape.setPaused(false)
        expect(edgeEscape.wallClimb?.phase == .holding && !edgeEscape.locomotion.isActive,"Resume hanging cannot restart horizontal flee")
        for _ in 0..<600 { if edgeEscape.wallClimb == nil { break }; edgeEscape.advance(by:1.0/60) }
        expect(edgeEscape.activeSequenceID == .flee && edgeEscape.sequencePlayer.index == 1 && edgeEscape.animator.wallRotation == 0 && edgeEscape.animator.activity == .idle,"hang completes into quiet recovery without another ground squash or restarted chain")
        edgeEscape.shutdown()

        for side in PetWallSide.allCases {
            for unit in [0.0,1.0] {
                let wall=PetWindowController(character:pack,defaults:UserDefaults(suiteName:"com.nook.tests.cry-wall")!,randomUnit:{unit})
                wall.panel.setFrameOrigin(CGPoint(x:side == .left ? screen.minX+170 : screen.maxX-340,y:screen.midY-90))
                wall.startSequence(.angry,trigger:.manual)
                wall.interact(at:CGPoint(x:side == .left ? wall.panel.frame.maxX-10 : wall.panel.frame.minX+10,y:wall.panel.frame.midY))
                for _ in 0..<600 { if wall.wallClimb != nil { break }; wall.advance(by:1.0/60) }
                expect(wall.wallClimb?.side == side && wall.wallClimb?.phase == .climbing,"cry escape reaches correct wall and enters vertical climb")
                expect(wall.wallClimb?.upward == (unit == 0),"cry climb supports both upward and downward with room")
                let headX = pack.poses.first { $0.sourceName == "jump_03.png" }!.nativeFacing.rawValue * Double(wall.animator.mirrorScale)
                let headY = headX * sin(wall.animator.wallRotation * .pi/180)
                expect(unit == 0 ? headY < 0 : headY > 0,"crying head points along actual vertical movement on either wall")
                let origin=wall.panel.frame.origin, token=wall.sequencePlayer.generation
                wall.setPaused(true)
                for _ in 0..<60 { wall.advance(by:1.0/60) }
                expect(wall.panel.frame.origin == origin && wall.wallClimb?.phase == .climbing,"Pause freezes active crying climb")
                wall.setPaused(false)
                for _ in 0..<30 { wall.advance(by:1.0/60) }
                expect(wall.panel.frame.origin.y != origin.y && wall.sequencePlayer.generation == token,"Resume continues vertical climb with same token")
                for _ in 0..<1500 {
                    if wall.wallClimb == nil { break }
                    wall.advance(by:1.0/60)
                    let visible=wall.animator.visibleRect(in:wall.panel.frame.size,animated:true).offsetBy(dx:wall.panel.frame.minX,dy:wall.panel.frame.minY)
                    expect(screen.insetBy(dx:-0.5,dy:-0.5).contains(visible),"rotated crying/hanging outline stays within screen")
                }
                expect(wall.sequencePlayer.index == 1 && wall.wallClimb == nil,"both walls and vertical directions recover after hang")
                wall.shutdown()
            }
        }
        let interrupted=PetWindowController(character:pack,defaults:UserDefaults(suiteName:"com.nook.tests.cry-cancel")!,randomUnit:{0})
        func startWallEscape() {
            interrupted.resetPosition()
            interrupted.panel.setFrameOrigin(CGPoint(x:screen.maxX-340,y:screen.midY-90))
            interrupted.startSequence(.angry,trigger:.manual)
            interrupted.interact(at:CGPoint(x:interrupted.panel.frame.minX+10,y:interrupted.panel.frame.midY))
            for _ in 0..<600 { if interrupted.wallClimb != nil { break };interrupted.advance(by:1.0/60) }
        }
        startWallEscape()
        let cryDragStart=CGPoint(x:interrupted.panel.frame.midX,y:interrupted.panel.frame.midY)
        interrupted.pointerDown(at:cryDragStart,time:200)
        interrupted.pointerDragged(at:CGPoint(x:cryDragStart.x-30,y:cryDragStart.y),time:200.2)
        expect(interrupted.wallClimb == nil && interrupted.activeSequenceID == nil && interrupted.animator.wallRotation == 0,"drag immediately clears crying climb and token")
        interrupted.pointerUp(at:CGPoint(x:cryDragStart.x-30,y:cryDragStart.y),time:201)
        startWallEscape();interrupted.finishWallClimb(immediately:true)
        expect(interrupted.wallClimb == nil && interrupted.sequencePlayer.index == 1,"manual end skips hanging and immediately enters real recovery")
        startWallEscape();interrupted.setPaused(true);interrupted.resetPosition();interrupted.setPaused(false)
        expect(interrupted.wallClimb == nil && interrupted.activeSequenceID != .flee && interrupted.animator.wallRotation == 0,"Reset during paused crying climb clears all phases")
        interrupted.shutdown()

        let animator=PetAnimator(character:pack), size=CGSize(width:180,height:180)
        let names=["run_01.png","walk_02.png","jump_03.png"]
        for pose in animator.availablePoses {
            let sprite=animator.sprite(for:pose)
            let rect=animator.visibleRect(in:size,sprite:sprite,wallRotation:0)
            expect(CGRect(x:7,y:7,width:166,height:166).contains(rect),"all 45 visible outlines fit host after calibration: \(pose.id)")
            if names.contains(pose.sourceName) {
                let old=PetSpriteLayout(container:size,imageSize:sprite.image!.size,footBaseline:pose.footBaseline)
                let oldRect=old.visibleRect(alpha:sprite.alphaBounds,container:size)
                let layout=PetSpriteLayout(container:size,imageSize:sprite.image!.size,footBaseline:pose.footBaseline,poseScale:pose.scale,
                                           offsetX:pose.offsetX,offsetY:pose.offsetY,alphaBounds:sprite.alphaBounds)
                let line=layout.center.y-layout.size.height/2+layout.size.height*layout.anchor.y
                expect(near(line,156),"moving poses preserve configured contact line")
                expect(rect.height > oldRect.height,"visible moving body grows without modifying source canvas")
                expect(abs(rect.minY-24) < 1,"actual moving foot contact stays within one pt")
                NSLog("[Nook scale sample] source=\(pose.sourceName) old=\(oldRect.size) new=\(rect.size) contact=\(rect.minY)")
            }
        }
        reset();c.startSequence(.angry,trigger:.manual);click(c.panel.frame.minX+20)
        for _ in 0..<330 {
            c.advance(by:1.0/60)
            let rect=c.animator.visibleRect(in:size,animated:true).offsetBy(dx:c.panel.frame.minX,dy:c.panel.frame.minY)
            expect(screen.insetBy(dx:-1,dy:-1).contains(rect),"larger crying run stays inside visible screen")
        }
        reset()
        let start=CGPoint(x:screen.midX,y:screen.midY)
        c.pointerDown(at:start,time:200)
        c.pointerDragged(at:CGPoint(x:start.x+120,y:start.y+70),time:200.08)
        c.pointerUp(at:CGPoint(x:start.x+170,y:start.y+95),time:200.10)
        expect(c.physics.isActive && !c.locomotion.isActive,"throw remains exclusive after drag")
        var steps=0
        while c.physics.isActive && steps < 1200 {
            c.advance(by:1.0/60);steps += 1
            let rect=c.animator.visibleRect(in:size,animated:true).offsetBy(dx:c.panel.frame.minX,dy:c.panel.frame.minY)
            expect(screen.insetBy(dx:-1,dy:-1).contains(rect),"throw envelope contains animated Pose after scale changes")
        }
        expect(!c.physics.isActive && c.throwRecoveryCount == 1 && c.landingFeedbackCount == 1,"larger envelope preserves first landing lock/single finish")
        var missing=pack;missing.poses.removeAll { $0.locomotionType == .run }
        let fallback=PetWindowController(character:missing,defaults:UserDefaults(suiteName:"com.nook.tests.flee-missing")!,randomUnit:{0.5})
        fallback.startSequence(.angry,trigger:.manual);fallback.interact()
        expect(fallback.activeSequenceID != .flee && fallback.animator.sprite.image != nil,"missing crying Pose keeps safe click feedback")
        fallback.shutdown(); c.shutdown()
        expect(pack.poses.count == 45 && pack.animations.allSatisfy { $0.frames.isEmpty },"runtime count and static boundary unchanged")
        print("PASS click escape and movement scale: \(checks-before) assertions")
    }

    static func testThrowEdgeProfiles() {
        let before=checks
        var pack=CharacterCatalog.initial
        pack.resourceDirectory=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent(".build/Nook.app/Contents/Resources")
        let screen=NSScreen.main!.visibleFrame
        let a=PetAnimator(character:pack),size=CGSize(width:180,height:180)
        let old=(a.availablePoses.map { a.sprite(for:$0) }+[a.sprite(for:nil)]).reduce(CGRect.null) {
            $0.union(a.visibleRect(in:size,sprite:$1,wallRotation:0))
        }.insetBy(dx:-16,dy:-16)
        let flight=a.availablePoses.first(where:PetPoseQuery.flight.matches)!
        for mirrored in [false,true] {
            for tilt in [-14.0,0,14] {
                a.throwRotationOverride=tilt;a.showPose(flight,mirrored:mirrored,crossfade:false);a.setActivity(.throw)
                let body=a.visibleRect(in:size,animated:true),content=a.throwCollisionEnvelope(in:size)
                expect(body == content,"fixed flight profile exactly matches currently rendered tilt and mirror")
                let range=PetScreenBounds(visibleFrame:screen,windowSize:size,visibleContent:content,margin:4).fixingFloor(at:screen.minY-20).originRange
                let gaps=[range.minX+body.minX-screen.minX,screen.maxX-(range.maxX+body.maxX),screen.maxY-(range.maxY+body.maxY)]
                expect(gaps.allSatisfy { abs($0-4) < 0.001 },"both side walls and ceiling retain only 4pt visible guard")
                print("MEASURE throw edges mirror=\(mirrored) tilt=\(tilt) oldGap=\(body.minX-old.minX),\(old.maxX-body.maxX),\(old.maxY-body.maxY) newGap=\(gaps) floorOrigin=\(range.minY)")
            }
        }
        let b=PetScreenBounds(visibleFrame:screen,windowSize:size,visibleContent:a.throwCollisionEnvelope(in:size),margin:4)
        let fixed=b.fixingFloor(at:screen.minY-20)
        expect(fixed.originRange.minX == b.originRange.minX && fixed.originRange.maxX == b.originRange.maxX && fixed.originRange.maxY == b.originRange.maxY,"fixed floor changes no side or top plane")
        var inputTime=300.0
        for velocity in [CGVector(dx:-1200,dy:350),CGVector(dx:1200,dy:350),CGVector(dx:650,dy:1000)] {
            let c=PetWindowController(character:pack,defaults:UserDefaults(suiteName:"com.nook.tests.throw-edge")!,randomUnit:{0.5})
            let origin=CGPoint(x:velocity.dy > 900 ? screen.midX-90 : (velocity.dx < 0 ? screen.minX+210 : screen.maxX-390),y:velocity.dy > 900 ? screen.maxY-300 : screen.minY+350)
            c.panel.setFrameOrigin(origin);c.beginIdle()
            let start=CGPoint(x:origin.x+90,y:origin.y+90)
            c.pointerDown(at:start,time:inputTime)
            c.pointerDragged(at:CGPoint(x:start.x+velocity.dx*0.025,y:start.y+velocity.dy*0.025),time:inputTime+0.025)
            c.pointerUp(at:CGPoint(x:start.x+velocity.dx*0.05,y:start.y+velocity.dy*0.05),time:inputTime+0.05)
            inputTime += 10
            expect(c.physicsSource == .userThrow && c.throwProfileChangeCount == 1,"release creates one current-flight profile, no all-character union")
            let floor=c.throwBounds!.originRange.minY
            let initialRange=c.throwBounds!.originRange,initialCount=c.throwProfileChangeCount
            c.advance(by:1.0/120)
            expect(c.throwBounds!.originRange == initialRange && c.throwProfileChangeCount == initialCount,"ordinary airborne tick cannot rebuild collision bounds")
            let paused=c.panel.frame.origin
            c.setPaused(true)
            for _ in 0..<15 { c.advance(by:1.0/60) }
            expect(c.panel.frame.origin == paused && c.throwBounds!.originRange == initialRange,"Pause freezes original throw geometry")
            c.setPaused(false)
            var locked:String?,rebound=false
            for _ in 0..<1500 {
                if !c.physics.isActive { break }
                c.advance(by:1.0/120)
                expect(c.throwBounds!.originRange.minY == floor,"flight/reaction/fallen/fade events never move the floor")
                if c.physics.isActive, let id=c.lockedLandingPoseID {
                    if locked == nil { locked=id }
                    expect(id == locked && c.animator.currentPose?.id == locked && c.landingFeedbackCount == 1,"first impact stays locked through new side profiles")
                    rebound = rebound || c.throwPhase == .rebound
                }
                let visible=c.animator.visibleRect(in:size,animated:true).offsetBy(dx:c.panel.frame.minX,dy:c.panel.frame.minY)
                expect(screen.insetBy(dx:-1,dy:-1).contains(visible),"actual flight and locked fallen remain visible with tight planes")
            }
            expect(!c.physics.isActive && c.throwRecoveryCount == 1 && locked != nil,"new profiles preserve settlement and one Lie endpoint")
            expect(c.throwProfileChangeCount < 20,"collision profiles change only on a few presentation events, never each tick")
            if velocity.dy < 900 { expect(rebound,"high horizontal throw retains true floor rebound") }
            c.resetPosition()
            expect(c.throwBounds == nil && c.lockedLandingPoseID == nil && c.animator.throwRotationOverride == nil,"Reset clears controller throw geometry independently of animator fixture")
            c.shutdown()
        }
        for name in ["run_01.png","walk_02.png","jump_03.png"] {
            let c=PetWindowController(character:pack,defaults:UserDefaults(suiteName:"com.nook.tests.throw-from-moving")!,randomUnit:{0.5})
            c.panel.setFrameOrigin(CGPoint(x:screen.midX-90,y:screen.midY-90))
            c.previewPose(id:pack.poses.first { $0.sourceName == name }!.id)
            c.pointerDown(at:CGPoint(x:screen.midX,y:screen.midY),time:600)
            c.pointerUp(at:CGPoint(x:screen.midX+60,y:screen.midY+20),time:600.05)
            expect(c.physics.isActive && PetPoseQuery.flight.matches(c.animator.currentPose!),"scaled moving pose can be dragged and thrown through same flight pipeline")
            expect(c.animator.previousSprite == nil && c.throwProfileChangeCount == 1,"enlarged previous movement canvas cannot enlarge release collision shape")
            expect(c.throwBounds!.originRange.minY == screen.minY-20,"scaled moving pose cannot change fixed ground")
            c.shutdown()
        }
        let rounding=PetScreenBounds(visibleFrame:screen,windowSize:size,visibleContent:CGRect(x:40,y:23.65,width:100,height:70),margin:4)
        let rounded=CGPoint(x:screen.midX-90,y:screen.minY-20)
        expect(PetLocomotion.directedTarget(from:rounded,direction:.right,within:rounding) != nil,"half-point native rounding cannot block parallel horizontal movement")
        expect(PetLocomotion.directedTarget(from:CGPoint(x:rounded.x,y:rounding.originRange.minY-2),direction:.right,within:rounding) == nil,"rounding tolerance does not permit actual out-of-bounds travel")
        for direction:PetMovementDirection in [.left,.right] {
            let c=PetWindowController(character:pack,defaults:UserDefaults(suiteName:"com.nook.tests.throw-floor-travel")!,randomUnit:{0.5})
            c.panel.setFrameOrigin(rounded)
            c.previewPose(id:"idle_look_down_left_01")
            expect(c.beginLocomotion(direction:direction,manual:true),"horizontal walking can start at fixed throw floor after native rounding")
            c.resetPosition();c.panel.setFrameOrigin(rounded)
            c.startSequence(.angry,trigger:.manual)
            c.interact(at:CGPoint(x:direction == .right ? c.panel.frame.minX+10 : c.panel.frame.maxX-10,y:c.panel.frame.midY))
            expect(c.activeSequenceID == .flee && c.locomotion.isActive && c.animator.currentPose?.sourceName == "jump_03.png","crying escalation can start horizontally from settled throw floor")
            c.shutdown()
        }
        // Missing airborne art still uses one safe fallback, and ground placement remains fixed.
        var missing=pack;missing.poses.removeAll(where:PetPoseQuery.flight.matches)
        let fallback=PetWindowController(character:missing,defaults:UserDefaults(suiteName:"com.nook.tests.throw-edge-missing")!,randomUnit:{0.5})
        fallback.panel.setFrameOrigin(CGPoint(x:screen.midX-90,y:screen.midY-90));fallback.beginIdle()
        fallback.pointerDown(at:CGPoint(x:screen.midX,y:screen.midY),time:400)
        fallback.pointerUp(at:CGPoint(x:screen.midX+60,y:screen.midY+20),time:400.05)
        expect(fallback.physics.isActive && fallback.animator.sprite.image != nil && fallback.throwBounds != nil,"missing flight uses default image with bounded geometry")
        let token=fallback.sequencePlayer.generation
        fallback.pointerDown(at:fallback.panel.frame.origin,time:401)
        expect(!fallback.physics.isActive && fallback.throwBounds == nil && fallback.animator.throwRotationOverride == nil && fallback.sequencePlayer.generation != token,"drag interruption clears cached geometry and frozen tilt")
        fallback.shutdown()
        expect(pack.poses.count == 45 && pack.animations.allSatisfy { $0.frames.isEmpty },"tight collision profiles preserve static 45-pose pack")
        print("PASS throw edge profiles: \(checks-before) assertions")
    }

    static func testThrowStrengthAndShortRecovery() {
        let before=checks, policy=PetThrowLandingPolicy()
        func impact(_ speed: CGFloat,_ height: CGFloat,_ horizontal: CGFloat = 0) -> PetPhysics.LandingImpact {
            .init(verticalSpeed:speed,horizontalSpeed:horizontal,dropHeight:height)
        }
        for (v,h,expected) in [(649.9,300.0,PetThrowLandingStrength.light),(650.0,160.0,.heavy),
                              (700.0,159.9,.light),(700.0,160.0,.heavy),(749.9,20.0,.light),(750.0,20.0,.heavy),
                              (300.0,500.0,.light),(100.0,10.0,.light)] {
            expect(policy.classify(impact(v,h,1400)) == expected,"actual impact and descent thresholds have deterministic inclusive boundaries")
        }
        var tuned=policy;tuned.heavyImpactSpeed=850;tuned.supportedImpactSpeed=750;tuned.supportingDropHeight=200
        expect(tuned.classify(impact(800,100)) == .light && tuned.classify(impact(850,0)) == .heavy,"reaction thresholds independently tunable without changing physics")
        expect(PetBehaviorTiming.throwRest == 2...4 && PetBehaviorTiming.lie == 25...50 && PetBehaviorTiming.sleep == 45...90,"only user-throw Lie timing shortened")

        let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
        var pack=CharacterCatalog.initial;pack.resourceDirectory=root.appendingPathComponent(".build/Nook.app/Contents/Resources")
        let defaults=UserDefaults(suiteName:"com.nook.tests.throw-strength.\(UUID().uuidString)")!
        let frame=NSScreen.main!.visibleFrame
        var unit=0.5
        let c=PetWindowController(character:pack,defaults:defaults,randomUnit:{unit})
        defer {c.shutdown()}
        func tick(_ seconds: Double) { for _ in 0..<Int(seconds*120) {c.advance(by:1.0/120)} }
        func launch(_ height: CGFloat,_ vx: CGFloat,_ vy: CGFloat,_ nearWall: Bool = false) {
            c.beginIdle();c.panel.setFrameOrigin(CGPoint(x:nearWall ? frame.maxX-200 : frame.midX-90,y:frame.minY-20+height))
            let p=CGPoint(x:frame.midX,y:frame.midY)
            c.pointerDown(at:p,time:100)
            c.pointerUp(at:CGPoint(x:p.x+vx*0.04,y:p.y+vy*0.04),time:100.04)
            expect(c.throwLandingStrength == nil && c.throwLandingImpact == nil && c.physics.isActive,"each throw resets intensity and defers decision until actual first contact")
        }
        var strengths:Set<String>=[], repeatContacts=0
        for (height,vx,vy,wall) in [(0.0,350.0,-30.0,false),(30.0,1200.0,0.0,true),
                                    (300.0,900.0,-500.0,false),(450.0,1100.0,100.0,true),
                                    (120.0,400.0,0.0,false),(130.0,400.0,0.0,false),(140.0,400.0,0.0,false),(180.0,400.0,0.0,false),(195.0,400.0,0.0,false)] {
            launch(height,vx,vy,wall)
            var locked:String?,lastElapsed=0.0
            for _ in 0..<1800 {
                if !c.physics.isActive {break}
                let hadContact=c.throwLandingStrength != nil
                c.advance(by:1.0/120)
                if let sample=c.throwLandingImpact,let strength=c.throwLandingStrength {
                    expect(strength == policy.classify(sample),"classification remains tied to first actual impact, never later max impact")
                    strengths.insert(strength.rawValue)
                    if c.physics.isActive {
                        if locked == nil {locked=c.lockedLandingPoseID}
                        expect(c.animator.currentPose?.id == locked && c.landingFeedbackCount == 1,"both normal and fallen first-contact poses lock through wall/bounce/slide")
                        expect(strength == .heavy ? c.animator.currentPose?.posture == .fallen : [.sitting,.standing].contains(c.animator.currentPose!.posture),"light uses normal upright; heavy uses fallen")
                        expect(c.animator.activityElapsed >= lastElapsed,"later ground contact never restarts squash")
                        if !hadContact && strength == .light {
                            let point=c.physics.position,velocity=c.physics.velocity,phase=c.animator.activityElapsed
                            c.setPaused(true);tick(0.5)
                            expect(c.physics.position == point && c.physics.velocity == velocity && c.animator.activityElapsed == phase,"Pause freezes light contact slide and feedback")
                            c.setPaused(false)
                        }
                        lastElapsed=c.animator.activityElapsed
                    }
                    if hadContact && c.throwPhase == .rebound {repeatContacts += 1}
                } else {
                    expect(c.animator.currentPose?.posture != .fallen,"pre-ground wall reaction never shows a fallen pose")
                }
            }
            expect(!c.physics.isActive && c.throwRecoveryCount == 1 && c.landingFeedbackCount == 1,"one impact and one recovery even after walls and rebound")
            let strength=c.throwLandingStrength!,sample=c.throwLandingImpact!
            print("MEASURE throw strength height=\(height) vx=\(vx) vy=\(vy) wall=\(wall) impact=\(sample.verticalSpeed) descent=\(sample.dropHeight) strength=\(strength.rawValue) rest=\(c.sequencePlayer.remaining) pose=\(c.animator.currentPose!.sourceName)")
            if strength == .heavy {
                let rest=c.animator.currentPose?.id, duration=c.sequencePlayer.remaining
                expect(duration == 3 && pack.throwRecoveryPoseIDs.contains(rest ?? ""),"midpoint heavy recovery is one 3-second normal Lie")
                c.setPaused(true);tick(5)
                expect(c.sequencePlayer.remaining == duration && c.animator.currentPose?.id == rest,"Pause freezes short Lie recovery exactly")
                c.setPaused(false);tick(duration-0.02)
                expect(c.animator.currentPose?.id == rest && c.sequencePlayer.index == 0,"Lie remains until its sampled duration")
                tick(0.05)
                expect(c.sequencePlayer.index == 1 && [.sitting,.standing].contains(c.animator.currentPose!.posture),"at expiry explicit upright step replaces Lie")
                tick(4.1)
                expect(!c.sequencePlayer.isActive && c.animator.currentPose?.posture != .lying && c.poseDwellRemaining <= 45,"completion cannot quietly retain old Lie for 25-50 seconds")
            } else {
                let upright=c.animator.currentPose?.id
                expect(upright == c.lockedLandingPoseID && c.sequencePlayer.sequence!.steps.count == 1,"light settlement holds the same normal pose without Lie selection")
                tick(0.8)
                expect(!c.sequencePlayer.isActive && c.animator.currentPose?.id == upright,"light resumes daily behavior while retaining upright")
            }
        }
        expect(strengths == ["light","heavy"] && repeatContacts > 0,"real integration covers both strengths and rebound phases")
        for u in [0.0,1.0] {
            unit=u;launch(350,700,-300)
            while c.physics.isActive {c.advance(by:1.0/120)}
            expect(c.sequencePlayer.remaining == (u == 0 ? 2 : 4),"dedicated Lie recovery samples both range endpoints")
            let token=c.sequencePlayer.generation
            c.pointerDown(at:CGPoint(x:400,y:300),time:200)
            var old=c.sequencePlayer
            expect(c.throwLandingStrength == nil && c.lockedLandingPoseID == nil && !old.next(token:token),"drag cancels intensity, lock and short recovery generation")
            c.pointerUp(at:CGPoint(x:400,y:300),time:200.1)
        }
        launch(350,700,-300)
        for _ in 0..<500 {if c.throwLandingStrength != nil {break};c.advance(by:1.0/120)}
        c.resetPosition()
        expect(c.throwLandingStrength == nil && c.throwLandingImpact == nil && !c.physics.isActive,"Reset clears all intensity telemetry and ownership")
        print("PASS throw strength and short recovery: \(checks-before) assertions")
    }

    static func testEdgePlacementAndInwardSit() {
        let before=checks
        let frame=NSScreen.main!.visibleFrame, size=CGSize(width:180,height:180)
        func sample(_ gap: CGFloat,_ side: PetWallSide) -> CGRect {
            CGRect(x:side == .left ? frame.minX+gap : frame.maxX-gap-90,y:frame.midY,width:90,height:70)
        }
        for side:PetWallSide in [.left,.right] {
            expect(PetEdgePlacementPolicy.side(for:sample(18,side),in:frame) == side,"alpha edge enters at inclusive 18pt")
            expect(PetEdgePlacementPolicy.side(for:sample(18.01,side),in:frame) == nil,"fresh placement outside entry range is not mounted")
            expect(PetEdgePlacementPolicy.side(for:sample(31.9,side),in:frame,retaining:side) == side,"affinity retains through 32pt hysteresis band")
            expect(PetEdgePlacementPolicy.side(for:sample(32.01,side),in:frame,retaining:side) == nil,"leave threshold clears old wall affinity")
        }
        let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
        var pack=CharacterCatalog.initial;pack.resourceDirectory=root.appendingPathComponent(".build/Nook.app/Contents/Resources")
        let defaults=UserDefaults(suiteName:"com.nook.tests.edge-placement.\(UUID().uuidString)")!
        let c=PetWindowController(character:pack,defaults:defaults,randomUnit:{0.5})
        defer {c.shutdown()}
        func tick(_ seconds: Double) { for _ in 0..<Int(seconds*120) {c.advance(by:1.0/120)} }
        func outline() -> CGRect {c.animator.visibleRect(in:size,animated:true).offsetBy(dx:c.panel.frame.minX,dy:c.panel.frame.minY)}
        func place(side: PetWallSide?,gap:CGFloat = 4,speed:CGFloat = 0) {
            c.resetPosition();c.previewPose(id:"idle_look_down_left_01")
            let local=c.animator.visibleRect(in:size)
            c.panel.setFrameOrigin(CGPoint(x:side == nil ? frame.midX-90 :
                (side == .left ? frame.minX+gap-local.minX : frame.maxX-gap-local.maxX),y:frame.midY-90))
            let p=CGPoint(x:frame.midX,y:frame.midY)
            c.pointerDown(at:p,time:100)
            c.pointerDragged(at:CGPoint(x:p.x,y:p.y+10),time:100.2)
            // Hold before release unless explicitly testing a high-speed throw.
            c.pointerUp(at:CGPoint(x:p.x+speed*PetPointerTracker.sampleWindow,y:p.y+10),time:speed == 0 ? 100.7 : 100.22)
        }
        for side:PetWallSide in [.left,.right] {
            place(side:side)
            expect(c.wallClimb?.isPlaced == true && c.wallClimb?.side == side && c.wallClimb?.phase == .holding,"gentle edge drop enters placed hold rather than sit/climb")
            expect(!c.physics.isActive && !c.locomotion.isActive && c.wallClimb?.speed == 0,"drop hold owns no motion command")
            expect(c.animator.currentPose?.id == pack.wallClimbPoseID && abs(c.animator.wallRotation) == 90,"temporary explicit wall art used without reclassifying walk")
            let point=c.panel.frame.origin, remaining=c.wallClimb!.remaining, rect=outline()
            let gap=side == .left ? rect.minX-frame.minX : frame.maxX-rect.maxX
            NSLog("[TEST mounted] side=%@ gap=%f rect=%@ point=%@ transform=%@",side.rawValue,Double(gap),String(describing:rect),String(describing:point),String(describing:c.animator.pose))
            expect(abs(gap-4) <= 1.01,"mounted outline rests on 4pt side guard with native point quantization tolerance")
            tick(3)
            expect(c.panel.frame.origin == point && c.wallClimb?.phase == .holding && c.wallClimb!.remaining < remaining,"placed hold stays completely stationary, no vertical climb")
            c.setPaused(true);let frozen=c.wallClimb!.remaining;tick(5)
            expect(c.panel.frame.origin == point && c.wallClimb?.remaining == frozen,"Pause freezes placed hold")
            c.setPaused(false);tick(frozen+0.05)
            expect(c.wallClimb == nil && c.activeSequenceID == .sit,"Resume expires to genuine inward sit pipeline")
            let facing:PetFacing=side == .left ? .right : .left
            expect(c.animator.facing == facing && c.animator.currentPose!.nativeFacing.rawValue*Double(c.animator.mirrorScale) == facing.rawValue,"post-hang sitting faces screen interior")
            tick(0.2);expect(frame.insetBy(dx:-1,dy:-1).contains(outline()),"hanging to sit does not clip new static pose")
            place(side:side);let token=c.sequencePlayer.generation
            c.pointerDown(at:CGPoint(x:500,y:400),time:200)
            c.pointerDragged(at:CGPoint(x:side == .left ? 580 : 420,y:400),time:200.2)
            c.pointerUp(at:CGPoint(x:side == .left ? 580 : 420,y:400),time:200.7)
            expect(c.wallClimb == nil && c.animator.wallRotation == 0 && c.sequencePlayer.generation != token,"re-drag outside leave range cancels static attachment and old generation")
            place(side:side);c.interact()
            expect(c.wallClimb == nil && c.activeSequenceID == .click,"click exits hanging through existing real interaction")
            place(side:side);c.setPaused(true);c.resetPosition()
            expect(c.wallClimb == nil && c.animator.wallRotation == 0 && c.restingEdgeSide == nil,"Reset clears paused hang and side memory")
            c.setPaused(false)
        }
        c.setPaused(true);place(side:.left)
        expect(c.wallClimb?.isPlaced == true && c.isPaused,"manual gentle edge placement still attaches while paused")
        let pausedDropPoint=c.panel.frame.origin,pausedDropTime=c.wallClimb!.remaining
        tick(1)
        expect(c.panel.frame.origin == pausedDropPoint && c.wallClimb?.remaining == pausedDropTime,"new paused placement stays frozen until Resume")
        place(side:.right,speed:1200)
        expect(c.wallClimb == nil && !c.physics.isActive,"paused fast release never misclassifies as gentle hang; existing no-throw-while-paused rule retained")
        c.setPaused(false)
        place(side:nil)
        expect(c.wallClimb == nil && c.sequencePlayer.trigger == .drop,"non-edge placement preserves ordinary drop")
        place(side:.left,gap:45)
        expect(c.wallClimb == nil,"nearby but outside actual alpha entry range remains ordinary drop")
        place(side:.right,speed:1200)
        expect(c.physicsSource == .userThrow && c.wallClimb == nil,"fast release wins over wall placement proximity")
        c.resetPosition()
        // Repeated placements exercise the retained 18-32pt band without any tick-based pose switching.
        place(side:.left)
        let p=CGPoint(x:500,y:400)
        c.pointerDown(at:p,time:300)
        c.pointerDragged(at:CGPoint(x:520,y:400),time:300.2)
        c.pointerUp(at:CGPoint(x:520,y:400),time:300.7)
        expect(c.wallClimb?.isPlaced == true && c.wallClimb?.side == .left,"second small drag retains the same wall instead of jittering through sit")
        var absent=pack;absent.wallClimbPoseID="missing"
        let fallback=PetWindowController(character:absent,defaults:defaults,randomUnit:{0.5});defer {fallback.shutdown()}
        fallback.panel.setFrameOrigin(CGPoint(x:frame.minX-30,y:frame.midY-90))
        fallback.pointerDown(at:p,time:400);fallback.pointerDragged(at:CGPoint(x:480,y:400),time:400.2)
        fallback.pointerUp(at:CGPoint(x:480,y:400),time:400.7)
        expect(fallback.wallClimb == nil && fallback.sequencePlayer.trigger == .drop && fallback.animator.sprite.image != nil,"missing provisional art safely falls back to original drop")

        for side:PetWallSide in [.left,.right] {
            c.resetPosition();c.previewPose(id:"idle_look_down_left_01")
            let content=c.animator.visibleRect(in:size)
            c.panel.setFrameOrigin(CGPoint(x:side == .left ? frame.minX+4-content.minX : frame.maxX-4-content.maxX,y:frame.midY-90))
            let origin=c.panel.frame.origin
            c.startSequence(.sit,trigger:.arrival)
            let inward:PetFacing=side == .left ? .right : .left
            expect(c.animator.facing == inward,"arrival uses inward sit on both edges")
            expect(c.panel.frame.origin.y == origin.y,"horizontal orientation preserves baseline origin exactly")
            for _ in 0..<24 {c.advance(by:1.0/120);expect(frame.insetBy(dx:-1,dy:-1).contains(outline()),"crossfade mirror keeps old and new poses safely visible")}
        }
        // A selected non-mirrorable outward pose must choose another loaded normal sitting pose.
        var restricted=pack
        restricted.poses=restricted.poses.map {original in
            var value=original
            if value.id == "idle_look_down_left_01" {value.allowMirroring=false;value.nativeFacing = .left}
            return value
        }
        let alternative=PetWindowController(character:restricted,defaults:defaults,randomUnit:{0.5});defer {alternative.shutdown()}
        alternative.previewPose(id:"idle_look_down_left_01")
        let content=alternative.animator.visibleRect(in:size)
        alternative.panel.setFrameOrigin(CGPoint(x:frame.minX+4-content.minX,y:frame.midY-90))
        alternative.previewPose(id:"idle_look_down_left_01")
        expect(alternative.animator.currentPose?.id != "idle_look_down_left_01" && alternative.animator.facing == .right,"non-mirrorable outward sit replaced with eligible normal inward pose")
        expect(c.updateTimerCount == 0 && pack.poses.count == 45,"no extra timer or runtime asset registrations")
        print("PASS edge placement and inward sit: \(checks-before) assertions")
    }

    static func testBottomCornerPlacement() {
        let before = checks
        let frame = NSScreen.main!.visibleFrame, size = CGSize(width:180,height:180)
        func sample(_ side: PetWallSide, sideGap: CGFloat = 4, bottomGap: CGFloat) -> CGRect {
            CGRect(x:side == .left ? frame.minX+sideGap : frame.maxX-sideGap-90,
                   y:frame.minY+bottomGap,width:90,height:70)
        }
        for side: PetWallSide in [.left,.right] {
            expect(PetEdgePlacementPolicy.bottomCornerSide(for:sample(side,bottomGap:18),in:frame) == side,"bottom corner includes exactly 18pt actual alpha gap")
            expect(PetEdgePlacementPolicy.bottomCornerSide(for:sample(side,bottomGap:18.01),in:frame) == nil,"above bottom region keeps wall placement eligibility")
            expect(PetEdgePlacementPolicy.bottomCornerSide(for:sample(side,sideGap:31.9,bottomGap:18),in:frame,retaining:side) == side,"bottom precedence also overrides retained wall band")
            expect(PetEdgePlacementPolicy.bottomCornerSide(for:sample(side,sideGap:32.01,bottomGap:4),in:frame,retaining:side) == nil,"outside side retention remains ordinary floor drop")
        }
        expect(PetEdgePlacementPolicy.bottomCornerSide(for:CGRect(x:frame.midX,y:frame.minY+4,width:90,height:70),in:frame) == nil,"middle floor is not a side corner")
        expect(PetEdgePlacementPolicy.bottomCornerSide(for:.null,in:frame) == nil,"invalid alpha outline does not create a corner")
        let root = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
        var pack = CharacterCatalog.initial
        pack.resourceDirectory = root.appendingPathComponent(".build/Nook.app/Contents/Resources")
        let suite = "com.nook.tests.bottom-corner.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        let c = PetWindowController(character:pack,defaults:defaults,randomUnit:{0.5})
        defer { c.shutdown() }
        func tick(_ seconds: Double) { for _ in 0..<Int(seconds*120) { c.advance(by:1.0/120) } }
        func place(_ side: PetWallSide?, bottomGap: CGFloat, fast: Bool = false) {
            c.resetPosition(); c.previewPose(id:"idle_look_down_left_01"); tick(0.2)
            let local = c.animator.visibleRect(in:size,animated:true)
            c.panel.setFrameOrigin(CGPoint(x:side == nil ? frame.midX-90 :
                (side == .left ? frame.minX+4-local.minX : frame.maxX-4-local.maxX),
                y:frame.minY+bottomGap-local.minY+10))
            let p = CGPoint(x:frame.midX,y:frame.midY)
            c.pointerDown(at:p,time:100)
            c.pointerDragged(at:CGPoint(x:p.x,y:p.y-10),time:100.2)
            c.pointerUp(at:CGPoint(x:p.x,y:p.y-10-(fast ? 1200*PetPointerTracker.sampleWindow : 0)),time:fast ? 100.22 : 100.7)
        }
        for side: PetWallSide in [.left,.right] {
            for gap: CGFloat in [4,17] {
                place(side,bottomGap:gap)
                expect(c.wallClimb == nil && c.animator.wallRotation == 0,"bottom corner gentle drop never mounts a wall")
                expect(c.activeSequenceID == .recovery && c.sequencePlayer.trigger == .drop && c.sequencePlayer.index == 0,"corner placement uses genuine cancellable drop recovery")
                expect(c.animator.currentPose?.posture == .sitting && [.neutral,.rest].contains(c.animator.currentPose!.primaryCategory),"corner immediately chooses a normal seated pose")
                let inward: PetFacing = side == .left ? .right : .left
                expect(c.animator.facing == inward && c.animator.currentPose!.nativeFacing.rawValue*Double(c.animator.mirrorScale) == inward.rawValue,"left/right corner sit faces interior with existing mirror rules")
                expect(!c.physics.isActive && !c.locomotion.isActive && c.throwPhase == nil,"gentle corner is not a user throw or moving wall action")
                let seatedID = c.animator.currentPose?.id
                tick(0.8)
                expect(c.activeSequenceID == nil && c.animator.currentPose?.id == seatedID && c.wallClimb == nil,"corner short feedback ends keeping seated daily pose")
                let outline = c.animator.visibleRect(in:size,animated:true).offsetBy(dx:c.panel.frame.minX,dy:c.panel.frame.minY)
                expect(frame.insetBy(dx:-1,dy:-1).contains(outline),"corner transition preserves visible alpha inside work area")
            }
            place(side,bottomGap:21)
            expect(c.wallClimb?.isPlaced == true && c.wallClimb?.phase == .holding,"immediately above corner region side wall still hangs")
            place(side,bottomGap:4,fast:true)
            expect(c.physicsSource == .userThrow && c.physics.isActive && c.wallClimb == nil,"fast release inside corner still launches original throw")
            c.setPaused(true); place(side,bottomGap:4)
            let remaining = c.sequencePlayer.remaining
            tick(1)
            expect(c.isPaused && c.wallClimb == nil && c.sequencePlayer.remaining == remaining,"paused gentle corner placement chooses sit and freezes recovery")
            c.setPaused(false); tick(0.8)
            expect(c.activeSequenceID == nil && c.animator.currentPose?.posture == .sitting,"Resume completes corner recovery normally")
            place(side,bottomGap:4)
            let token = c.sequencePlayer.generation
            c.pointerDown(at:CGPoint(x:500,y:400),time:200)
            c.pointerDragged(at:CGPoint(x:500,y:480),time:200.2)
            expect(c.sequencePlayer.generation != token && !c.sequencePlayer.isActive && c.animator.activity == .drag,"drag immediately cancels corner recovery")
            c.pointerUp(at:CGPoint(x:500,y:480),time:200.7)
            expect(c.wallClimb?.isPlaced == true,"dragging away from floor restores existing side wall hold")
            place(side,bottomGap:4); c.interact()
            expect(c.sequencePlayer.trigger == .click && c.activeSequenceID != .recovery && c.wallClimb == nil,"corner click still goes through interaction priority including existing escalation")
            c.resetPosition()
            expect(c.activeSequenceID == nil && c.restingEdgeSide == nil,"Reset clears corner side and generation state")
        }
        place(nil,bottomGap:4)
        if case .hold? = c.sequencePlayer.step?.action {
            expect(c.wallClimb == nil && c.sequencePlayer.trigger == .drop,"ordinary middle bottom light placement stays on previous hold/drop path")
        } else { expect(false,"ordinary middle bottom placement must retain hold feedback") }
        expect(pack.poses.count == 45 && c.updateTimerCount == 0,"corner fix adds no runtime pose or timer")
        print("PASS bottom corner placement: \(checks-before) assertions")
    }

    static func testXcodeBundle(path: String) {
        let bundle = Bundle(url: URL(fileURLWithPath: path))!
        expect(bundle.url(forResource: "Assets", withExtension: "car") != nil, "Xcode compiled asset catalog exists")
        for name in CharacterCatalog.initial.poses.map(\.imageName) + [CharacterCatalog.initial.assetName] {
            let image = bundle.image(forResource: NSImage.Name(name))
            expect(image != nil && image!.size.width > 0 && image!.size.height > 0, "Xcode asset loads by registered name: \(name)")
            let bitmap = image?.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0) }
            expect(bitmap?.hasAlpha == true, "Xcode asset retains alpha: \(name)")
        }
        print("PASS Xcode Assets.car: \(CharacterCatalog.initial.poses.count) Pose assets plus legacy fallback load with alpha")
    }
    static func testWindowsParity() {
        let before = checks
        let suite = "NookParityTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        var pack = CharacterCatalog.initial
        pack.resourceDirectory = root.appendingPathComponent(".build/Nook.app/Contents/Resources")
        let c = PetWindowController(character: pack, defaults: defaults, randomUnit: { 0.5 })
        defer { c.shutdown() }
        c.show()
        let size = c.panel.frame.size
        func titles(_ menu: NSMenu) -> [String] { menu.items.map { $0.isSeparatorItem ? "-" : $0.title } }
        func child(_ menu: NSMenu, _ name: String) -> NSMenu { menu.item(withTitle: name)!.submenu! }

        let menu = c.contextMenu()
        expect(titles(menu) == ["暂停", "互动", "行走", "跑动", "动作", "进阶", "-", "召回到主屏", "退出 Nook"], "right-click menu order matches Windows")
        let advanced = child(menu, "进阶")
        expect(titles(advanced) == ["八向行走", "走到屏幕边缘", "爬墙", "调试行为"], "advanced menu matches Windows")
        expect(child(advanced, "八向行走").items.count == 8, "eight movement commands")
        expect(child(advanced, "走到屏幕边缘").items.count == 4, "four edge commands")
        expect(child(advanced, "爬墙").items.count == 6 && !child(advanced, "爬墙").items[0].isEnabled, "wall menu and art notice")
        expect(child(advanced, "调试行为").items.count == 10, "debug behavior commands")
        c.togglePause()
        expect(c.isPaused && c.contextMenu().items[0].title == "继续", "pause toggle switches to resume")
        c.togglePause()

        let status = PetStatusItem(controller: c)
        defer { status.remove() }
        func press(_ title: String) {
            status.menuNeedsUpdate(status.menu)
            let item = status.menu.item(withTitle: title)!
            expect(NSApplication.shared.sendAction(item.action!, to: item.target, from: item), "status menu dispatches \(title)")
        }
        expect(titles(status.menu) == ["隐藏小黑", "暂停", "召回到主屏", "-", "退出 Nook"], "status menu matches Windows tray")
        let icon = PetStatusItem.avatar(from: c.animator)
        expect(icon.size == NSSize(width: 18, height: 18) && !icon.isTemplate && icon.tiffRepresentation != nil, "colour avatar renders")

        press("暂停")
        let pausedOrigin = c.panel.frame.origin
        press("隐藏小黑")
        expect(c.isHidden && !c.panel.isVisible && c.updateTimerCount == 0, "hiding stops updates")
        status.menuNeedsUpdate(status.menu)
        expect(titles(status.menu)[0] == "显示小黑" && titles(status.menu)[1] == "继续", "status titles follow state")
        press("显示小黑")
        expect(!c.isHidden && c.panel.isVisible && c.updateTimerCount == 1, "showing restarts updates")
        expect(c.isPaused && c.panel.frame.origin == pausedOrigin, "showing keeps position and pause")
        press("继续")
        press("隐藏小黑")
        let primary = NSScreen.screens[0].visibleFrame
        c.panel.setFrameOrigin(CGPoint(x: primary.minX + 10, y: primary.minY + 10))
        press("召回到主屏")
        expect(!c.isHidden && c.panel.isVisible, "recall shows a hidden pet")
        expect(primary.intersects(c.animator.visibleRect(in: size).offsetBy(dx: c.panel.frame.minX, dy: c.panel.frame.minY)), "recall lands on the primary screen")

        // The hit test inverts the drawing transform; it must agree with the independently computed visible rect.
        func compareHitArea(_ label: String) {
            for _ in 0..<20 { c.animator.advance(by: 1.0 / 60, velocity: .zero, animate: false) }
            let expected = c.animator.visibleRect(in: size, animated: true)
            var left = CGFloat.infinity, right = -CGFloat.infinity, low = CGFloat.infinity, high = -CGFloat.infinity
            var hits = 0
            for row in 0..<180 {
                for column in 0..<180 {
                    let point = CGPoint(x: CGFloat(column) + 0.5, y: CGFloat(row) + 0.5)
                    guard c.animator.containsVisiblePixel(atViewPoint: point, in: size) else { continue }
                    hits += 1
                    left = min(left, point.x); right = max(right, point.x)
                    low = min(low, size.height - point.y); high = max(high, size.height - point.y)
                }
            }
            expect(hits > 500 && hits < 180 * 180, "only drawn pixels accept the mouse: \(label) hits=\(hits)")
            // Rotated artwork does not fill the corners of its bounding box, so require containment there.
            let slack: CGFloat = 2.5
            expect(left >= expected.minX - slack && right <= expected.maxX + slack &&
                   low >= expected.minY - slack && high <= expected.maxY + slack, "hit area stays inside the outline: \(label)")
            if c.animator.wallRotation == 0 && c.animator.pose.rotation == 0 {
                expect(abs(left - expected.minX) <= slack && abs(right - expected.maxX) <= slack &&
                       abs(low - expected.minY) <= slack && abs(high - expected.maxY) <= slack, "hit area matches the outline: \(label)")
            }
        }
        for pose in c.animator.availablePoses {
            c.animator.showPose(pose, mirrored: false, crossfade: false)
            compareHitArea(pose.id)
            c.animator.showPose(pose, mirrored: true, crossfade: false)
            compareHitArea(pose.id + " mirrored")
        }
        for rotation in [90.0, -90.0] {
            c.animator.wallRotation = rotation
            compareHitArea("wall \(rotation)")
        }
        c.animator.wallRotation = 0
        c.beginIdle()
        c.updateMousePassthrough(at: CGPoint(x: c.panel.frame.minX + 1, y: c.panel.frame.maxY - 1))
        expect(c.panel.ignoresMouseEvents, "transparent corner clicks through")
        c.updateMousePassthrough(at: CGPoint(x: c.panel.frame.minX - 500, y: c.panel.frame.minY - 500))
        expect(c.panel.ignoresMouseEvents, "pointer outside the panel is ignored")
        print("PASS Windows parity: \(checks - before) checks")
    }

    static func testChoreography() {
        let before = checks
        let definitions = PetBehaviorSequence.defaults
        let sit = definitions.first { $0.id == .sit }!
        let sleep = definitions.first { $0.id == .sleep }!
        var player = PetSequencePlayer()
        player.start(sleep, trigger: .automatic, unit: 0)
        let original = player.generation
        expect(player.isActive && player.index == 0 && player.remaining == 8, "sequence starts in sleep preparation lie step")
        expect(player.advance(by: 8, token: original, unit: 0) && player.index == 1, "next sequence step")
        player.cancel(); player.start(sit, trigger: .manual, unit: 0)
        let newToken = player.generation
        expect(!player.next(token: original) && player.generation == newToken && player.index == 0, "old completion token cannot alter replacement sequence")
        expect(!player.advance(by: 100, token: original) && player.remaining == 18, "old delayed tick ignored")
        player.advance(by: 18, token: newToken)
        expect(!player.isActive, "sequence completes without pending work")
        var rhythm = PetBehaviorRhythm()
        let walk = definitions.first { $0.id == .walk }!
        expect(rhythm.weight(for: sleep,state:.idle) == 0 && rhythm.weight(for:walk,state:.idle) == 0, "short idle excludes sleep and movement")
        rhythm.advance(by: 80,quiet:true)
        expect(rhythm.weight(for: sleep,state:.idle) > sleep.weight && rhythm.weight(for:walk,state:.idle) > walk.weight, "long quiet time adjusts weights")
        rhythm.record(sleep)
        expect(rhythm.isCooling(.sleep) && rhythm.weight(for:sleep,state:.idle)==0, "behavior cooldown")
        rhythm.advance(by:100,quiet:true)
        expect(rhythm.weight(for:sleep,state:.idle)==0, "last behavior cannot immediately repeat even after cooldown")
        rhythm.suppressSleep();expect(rhythm.isCooling(.sleep), "wake suppresses immediate resleep")
        expect(rhythm.clicked() == .click && rhythm.clicked() == .annoyed && rhythm.clicked() == .annoyed && rhythm.clicked() == .angry, "repeated clicks escalate")
        rhythm.record(definitions.first { $0.id == .angry }!)
        expect(rhythm.clicked() == .annoyed, "angry cooldown blocks repeat anger")
        rhythm.advance(by:9,quiet:false)
        expect(rhythm.clickCount==0 && rhythm.clicked() == .click, "click count decays after eight seconds")
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        var pack=CharacterCatalog.initial
        pack.resourceDirectory=root.appendingPathComponent(".build/Nook.app/Contents/Resources")
        let suite="com.nook.tests.choreography.\(UUID().uuidString)"
        let defaults=UserDefaults(suiteName:suite)!
        defer {defaults.removePersistentDomain(forName:suite)}
        let c=PetWindowController(character:pack,defaults:defaults)
        defer {c.shutdown()}
        func tick(_ seconds:Double) {for _ in 0..<Int(seconds*60) {c.advance(by:1.0/60)}}
        func finish() {for _ in 0..<15000 {if !c.sequencePlayer.isActive && !c.physics.isActive && !c.locomotion.isActive {break}; c.advance(by:1.0/60)}}
        c.show();c.show()
        expect(c.updateTimerCount==1, "show never duplicates the production timer")
        expect(c.startSequence(.sit,trigger:.manual,durationUnit:0), "manual sit sequence starts")
        expect(c.animator.currentPose?.primaryCategory == .rest && c.animator.currentPose?.posture == .sitting,"sit semantic query")
        tick(18.1);expect(c.activeSequenceID==nil && c.actionCategory == .idle,"sit sequence completes in idle")
        c.startSequence(.sleep,trigger:.manual,durationUnit:0)
        expect(c.animator.currentPose?.posture == .lying && c.actionCategory == .lie,"sleep begins awake lying")
        tick(8.1);expect(c.actionCategory == .sleep && c.animator.currentPose?.primaryCategory == .sleep,"sleep entry")
        expect(!c.beginLocomotion(manual:true),"sleep excludes travel")
        finish();expect(c.actionCategory == .idle && c.rhythm.isCooling(.sleep),"natural wake completes with sleep cooldown")
        c.previewPose(in:.sleep); c.interact()
        expect(c.activeSequenceID == .clickWake && c.animator.activity == .interaction,"click wake uses dedicated sequence")
        finish();expect(c.actionCategory == .idle,"click wake ends in idle")
        c.previewPose(in:.sleep)
        c.pointerDown(at:CGPoint(x:600,y:400),time:10)
        let dragToken=c.sequencePlayer.generation
        c.pointerDragged(at:CGPoint(x:570,y:430),time:10.1)
        expect(!c.sequencePlayer.isActive && c.animator.activity == .drag,"drag interrupts sleep")
        c.pointerUp(at:CGPoint(x:570,y:430),time:10.5)
        expect(c.activeSequenceID == .recovery && c.sequencePlayer.trigger == .dragWake,"sleep drag drop enters recovery instead of resleep")
        finish();expect(c.actionCategory == .idle && c.rhythm.isCooling(.sleep),"drag wake ends safely")
        expect(c.sequencePlayer.generation != dragToken,"cancelled sleep cannot resume after drop")
        tick(9)
        c.interact();let firstID=c.animator.currentPose?.id
        c.interact();expect(c.activeSequenceID == .annoyed && c.animator.currentPose?.emotion == .annoyed && c.animator.currentPose?.id != firstID,"second click changes semantic reaction")
        c.interact();c.interact();expect(c.activeSequenceID == .angry && c.rhythm.isCooling(.angry),"fourth click starts cooldown-bound angry sequence")
        finish();c.interact();expect(c.activeSequenceID != .angry,"anger cannot immediately recur");finish()
        c.startSequence(.sleep,trigger:.manual,durationUnit:0)
        let cancelToken=c.sequencePlayer.generation
        c.beginIdle();tick(9)
        expect(c.actionCategory != .sleep && c.sequencePlayer.generation != cancelToken,"cancelled lie-to-sleep has no delayed callback")
        c.startSequence(.sit,trigger:.manual)
        let frozen=c.animator.currentPose?.id
        c.setPaused(true);tick(90)
        expect(c.activeSequenceID==nil && c.animator.currentPose?.id==frozen,"pause cancels autonomous chain and retains pose")
        c.interact();finish();expect(c.animator.currentPose?.id==frozen && c.isPaused,"paused click returns to frozen pose")
        c.previewPose(in:.sleep);c.interact();finish()
        expect(c.actionCategory == .idle && c.animator.currentPose?.primaryCategory != .sleep && c.isPaused,"sleep click also wakes while paused")
        c.setPaused(false);expect(c.actionCategory == .idle,"resume restores scheduling from idle")
        let frame=c.panel.screen!.visibleFrame
        let safe=PetScreenBounds(visibleFrame:frame,windowSize:c.panel.frame.size,safeInset:20).originRange
        let origin=CGPoint(x:safe.midX,y:safe.midY)
        c.panel.setFrameOrigin(origin);c.beginIdle();tick(1.1)
        c.startSequence(.walk,trigger:.manual)
        expect(c.locomotion.isActive && c.activeSequenceID == .walk,"sequence delegates travel to existing locomotion")
        for _ in 0..<1200 {if !c.locomotion.isActive {break};c.advance(by:1.0/60)}
        expect(c.sequencePlayer.index==1 && c.animator.activity != .walk,"arrival starts settle step")
        finish();expect(c.actionCategory == .idle,"arrival follow-up ends idle")
        c.startRecovery(impact:100,trigger:.drop)
        let retained=c.animator.currentPose?.id
        expect(c.activeSequenceID == .recovery && c.animator.activity == .landing,"low impact squash recovery")
        c.chooseAndStartSequence(unitRandom:0.99)
        expect(c.activeSequenceID == .recovery && c.animator.currentPose?.id==retained,"recovery blocks random behavior")
        finish()
        c.startRecovery(impact:800,trigger:.landing)
        expect(c.animator.currentPose?.posture == .fallen,"high impact fallen reaction")
        finish();expect(c.actionCategory == .idle,"high impact recovery reaches idle")
        c.panel.setFrameOrigin(origin);c.beginIdle();tick(1.1)
        c.startSequence(.pounce,trigger:.manual,durationUnit:0)
        tick(0.8)
        expect(c.physicsSource == .specialImpulse && c.locomotion.velocity == .zero,"pounce uses explicitly owned existing physics")
        finish()
        let dx=abs(c.panel.frame.minX-origin.x)
        expect(dx >= 40 && dx <= 120 && frame.contains(c.panel.frame),"short impulse distance and screen boundary")
        c.panel.setFrameOrigin(origin);c.beginIdle()
        c.startSequence(.dive,trigger:.manual,durationUnit:0);finish()
        expect(near(c.panel.frame.minY,origin.y-60,tolerance:1) && frame.contains(c.panel.frame),"dive is short downward impulse")
        c.panel.setFrameOrigin(origin);c.beginIdle()
        c.startSequence(.sleep,trigger:.manual,durationUnit:0)
        c.pointerDown(at:CGPoint(x:600,y:400),time:20)
        c.pointerDragged(at:CGPoint(x:650,y:450),time:20.05)
        c.pointerUp(at:CGPoint(x:700,y:500),time:20.1)
        expect(c.physics.isActive && c.physicsSource == .userThrow && !c.sequencePlayer.isActive,"user throw exclusively replaces automatic sequence")
        for _ in 0..<1500 {if !c.physics.isActive {break};c.advance(by:1.0/60)}
        expect(!c.physics.isActive && c.activeSequenceID == .recovery,"real gravity landing enters recovery")
        finish();expect(c.actionCategory == .idle,"throw fully recovers")
        c.panel.setFrameOrigin(CGPoint(x:safe.minX+50,y:safe.midY));c.beginIdle()
        c.pointerDown(at:CGPoint(x:600,y:400),time:30)
        c.pointerDragged(at:CGPoint(x:560,y:420),time:30.05)
        c.pointerUp(at:CGPoint(x:510,y:445),time:30.1)
        tick(0.15)
        expect(c.physics.isActive && c.animator.currentPose?.posture != .fallen && (c.animator.currentPose?.emotion == .surprised || c.animator.currentPose?.primaryCategory == .airborne),"pre-ground wall reaction uses safe surprised art or flight fallback, never fallen")
        tick(0.5)
        expect(c.physics.isActive && c.animator.currentPose?.primaryCategory == .airborne,"wall reaction returns to airborne pose instead of sticking")
        finish()
        let menu=c.contextMenu().item(withTitle:"进阶")!.submenu!.item(withTitle:"调试行为")!.submenu!
        let item=menu.item(withTitle:"坐下休息")!
        expect(NSApplication.shared.sendAction(item.action!,to:item.target,from:item) && c.activeSequenceID == .sit,"debug menu calls real sequence pipeline")
        c.beginIdle()
        expect(!pack.poses.filter(PetPoseQuery.back.matches).contains { !$0.isFullBody },"automatic back turn excludes bust composition")
        var absent=pack;absent.poses=[]
        let fallback=PetWindowController(character:absent,defaults:defaults)
        expect(!fallback.startSequence(.sleep,trigger:.manual) && !fallback.startSequence(.pounce,trigger:.manual),"missing required resources remove sleep and impulse")
        expect(fallback.startSequence(.click,trigger:.click) && fallback.animator.sprite.image != nil,"missing reaction falls back safely")
        fallback.shutdown()
        expect(c.updateTimerCount==1,"all sequences share a single update timer")
        print("PASS choreography: \(checks-before) assertions for sequence lifecycle, cancellation, rhythm, wake, clicks, impulse, recovery and priorities")
    }

    static func testChineseEdgesAndWallClimb() {
        let before = checks
        let root = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
        var pack = CharacterCatalog.initial
        pack.resourceDirectory = root.appendingPathComponent(".build/Nook.app/Contents/Resources")
        let suite = "com.nook.tests.wall.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        var unit = 0.5
        let c = PetWindowController(character:pack,defaults:defaults,randomUnit:{unit})
        defer { c.shutdown() }
        c.show()
        let size = c.panel.frame.size
        let frame = c.panel.screen?.visibleFrame ?? NSScreen.main!.visibleFrame
        let center = CGPoint(x:frame.midX-size.width/2,y:frame.midY-size.height/2)
        func tick(_ seconds:Double) { for _ in 0..<Int(seconds*60) { c.advance(by:1.0/60) } }
        func reset() { c.setPaused(false);c.resetPosition();c.panel.setFrameOrigin(center);c.beginIdle() }
        func rect() -> CGRect { c.animator.visibleRect(in:size,animated:true).offsetBy(dx:c.panel.frame.minX,dy:c.panel.frame.minY) }
        func menuCheck(_ menu:NSMenu) {
            for item in menu.items where !item.isSeparatorItem {
                expect(item.title.replacingOccurrences(of:"Nook",with:"").range(of:"[A-Za-z]",options:.regularExpression) == nil,"all user-facing menu text is Chinese")
                if let submenu = item.submenu { menuCheck(submenu) }
            }
        }
        menuCheck(c.contextMenu())
        let exact = c.contextMenu().item(withTitle:"动作")!.submenu!.item(withTitle:"姿势预览")!.submenu!
        let poseItems = exact.items.flatMap { $0.submenu?.items ?? [] }
        expect(poseItems.count == 45,"Chinese exact previews retain 45 enabled poses")
        for pose in pack.poses {
            expect(poseItems.contains { ($0.representedObject as? String) == pose.id && $0.title == pose.displayName },"Chinese pose names use accepted art descriptions and stable IDs")
        }
        let mapping = try! JSONSerialization.jsonObject(with:Data(contentsOf:root.appendingPathComponent("docs/assets/POSE_MAPPING.json"))) as! [[String:Any]]
        for pose in c.animator.availablePoses {
            let info = mapping.first { ($0["poseID"] as? String) == pose.id }!
            let alpha = info["alphaBounds"] as! [Double]
            let actual = c.animator.sprite(for:pose).alphaBounds
            expect(near(actual.minX,alpha[0]/1024,tolerance:4.0/1024) && near(actual.minY,alpha[1]/1024,tolerance:4.0/1024) && near(actual.maxX,alpha[2]/1024,tolerance:4.0/1024) && near(actual.maxY,alpha[3]/1024,tolerance:4.0/1024),"bundle alpha bounds include faint antialias pixels near existing artwork metadata")
        }
        let content = CGRect(x:45,y:24,width:90,height:110)
        let visual = PetScreenBounds(visibleFrame:frame,windowSize:size,visibleContent:content)
        for x in [visual.originRange.minX,visual.originRange.maxX] {
            for y in [visual.originRange.minY,visual.originRange.maxY] {
                let window = CGRect(origin:CGPoint(x:x,y:y),size:size)
                expect(frame.contains(content.offsetBy(dx:x,dy:y)),"visible silhouette stays in visibleFrame at all four corners")
                expect(window.intersection(frame).width >= 72 && window.intersection(frame).height >= 72,"transparent overflow preserves draggable panel overlap")
            }
        }
        expect(visual.originRange.minX < frame.minX && visual.originRange.maxX > frame.maxX-size.width,"only transparent window margins may pass screen edges")
        defaults.set([Double(visual.originRange.minX),Double(visual.originRange.minY)],forKey:"nook.windowOrigin")
        expect(PetPositionStore(defaults:defaults).restoredOrigin(visibleFrames:[frame],windowSize:size,visibleContent:content) == CGPoint(x:visual.originRange.minX,y:visual.originRange.minY),"visual-edge position restores without forcing the full rectangle inwards")
        for direction in [PetMovementDirection.left,.right,.up,.down] {
            reset()
            expect(c.beginLocomotion(direction:direction,manual:true,speedUnit:0.5,toEdge:true),"explicit edge walk starts actual locomotion")
            for _ in 0..<8000 { if !c.locomotion.isActive { break };c.advance(by:1.0/60) }
            let r = rect()
            expect(frame.insetBy(dx:-1,dy:-1).contains(r),"all four edge routes keep visible character on-screen")
            let gap:CGFloat = switch direction { case .left:r.minX-frame.minX;case .right:frame.maxX-r.maxX;case .up:frame.maxY-r.maxY;default:r.minY-frame.minY }
            // Arrival selects a new resting pose; reach is verified on the actual travel endpoint separately.
            let target = c.panel.frame.origin
            expect(gap < 45 && !c.locomotion.isActive && target.x.isFinite,"edge arrival remains accessible after changing to a resting image")
        }
        for value in [0.0,0.5,0.99] {
            reset();unit=value
            let origin = c.panel.frame.origin
            expect(c.beginLocomotion(direction:.left,manual:true,speedUnit:0.5),"long single walk starts")
            let distance = hypot(c.locomotion.targetPoint!.x-origin.x,c.locomotion.targetPoint!.y-origin.y)
            let speed = hypot(c.locomotion.velocity.dx,c.locomotion.velocity.dy)
            expect(distance/speed >= 8.9 && distance/speed <= 16.1 && distance > speed*5,"target distance and actual travel duration both exceed old five-second segment")
            expect(near(speed,30),"long walk does not increase approved speed")
            var steps=0
            for _ in 0..<1200 { if !c.locomotion.isActive {break};c.advance(by:1.0/60);steps += 1 }
            expect(!c.locomotion.isActive,"long walk completes without a stale target")
            NSLog("[Nook walk sample] unit=\(value) speed=\(speed) targetDistance=\(distance) actualSeconds=\(Double(steps)/60) actualDistance=\(hypot(c.locomotion.position.x-origin.x,c.locomotion.position.y-origin.y))")
        }
        unit=0.5
        for side in PetWallSide.allCases {
            for upward in [true,false] {
                reset()
                let generation = c.sequencePlayer.generation
                expect(c.beginWallClimb(side:side,upward:upward),"manual wall sequence enters approach")
                for _ in 0..<8000 { if c.wallClimb?.phase != .approaching {break};c.advance(by:1.0/60) }
                expect(c.wallClimb?.phase == .climbing && !c.locomotion.isActive && !c.physics.isActive,"wall attachment owns motion after approach")
                expect(c.animator.currentPose?.id == pack.wallClimbPoseID && c.animator.currentPose?.primaryCategory != .locomotion,"wall visual uses explicit provisional low pose, not ordinary walking art")
                expect(abs(c.animator.wallRotation) == 90,"wall still is presented against the side")
                let initial = c.panel.frame.origin
                tick(0.5)
                expect((upward ? c.panel.frame.minY > initial.y : c.panel.frame.minY < initial.y),"wall movement follows requested vertical direction")
                expect(frame.insetBy(dx:-1,dy:-1).contains(rect()),"rotated silhouette stays visible against wall")
                c.setPaused(true)
                let paused = c.panel.frame.origin, remaining=c.wallClimb!.remaining, phase=c.animator.activityElapsed
                tick(3)
                expect(c.panel.frame.origin == paused && c.wallClimb?.remaining == remaining && c.animator.activityElapsed == phase,"Pause freezes wall position, progress and presentation")
                c.setPaused(false);tick(0.2)
                expect(c.wallClimb != nil && c.panel.frame.origin != paused,"Resume continues current climb")
                c.pointerDown(at:CGPoint(x:500,y:400),time:500)
                expect(c.wallClimb == nil && c.animator.wallRotation == 0 && c.sequencePlayer.generation != generation,"drag immediately cancels wall state and old sequence token")
                c.pointerDragged(at:CGPoint(x:520,y:420),time:500.1)
                c.pointerUp(at:CGPoint(x:520,y:420),time:500.5)
                expect(c.physicsSource == nil && c.throwPhase == nil,"gentle drop after climb stays independent")
            }
        }
        reset();c.beginWallClimb(side:.right,upward:true)
        for _ in 0..<10000 { if c.wallClimb == nil {break};c.advance(by:1.0/60) }
        expect(c.wallClimb == nil && c.animator.wallRotation == 0 && c.activeSequenceID == .sit,"wall duration/arrival exits to real quiet sit sequence")
        c.beginIdle();c.beginWallClimb(side:.left,upward:false);c.setPaused(true);c.resetPosition()
        expect(c.wallClimb == nil && !c.locomotion.isActive && c.animator.wallRotation == 0,"Reset clears paused approach/climb")
        c.setPaused(false);c.startSequence(.sleep,trigger:.manual,durationUnit:0);tick(8.1)
        expect(!c.beginWallClimb(side:.left,upward:true),"Sleep rejects wall entry")
        c.interact();expect(c.activeSequenceID == .clickWake,"sleep click remains wake pipeline")
        let auto = PetWindowController(character:pack,defaults:defaults,randomUnit:{0})
        defer {auto.shutdown()}
        func autoEdge() {
            auto.beginIdle()
            var walkingSprite = auto.animator.sprite(for:pack.poses.first { $0.sourceName == "run_01.png" })
            walkingSprite.mirrorOverride = false
            let content = auto.animator.visibleRect(in:size,sprite:walkingSprite)
            let range = PetScreenBounds(visibleFrame:frame,windowSize:size,visibleContent:content).originRange
            auto.panel.setFrameOrigin(CGPoint(x:range.minX+25,y:range.midY))
            expect(auto.beginLocomotion(direction:.left,manual:false,speedUnit:0.5,toEdge:true),"automatic edge approach uses normal locomotion")
            for _ in 0..<120 {if !auto.locomotion.isActive {break};auto.advance(by:1.0/60)}
        }
        autoEdge()
        expect(auto.wallClimb?.phase == .climbing && !auto.isManualAction,"rare automatic climb only starts after reaching an actual side edge")
        auto.finishWallClimb();autoEdge()
        expect(auto.wallClimb == nil && auto.activeSequenceID == .walk,"90-second wall cooldown suppresses immediate automatic repeat")
        let travel = PetLocomotion.speedRange(for:.walk)
        expect(travel == 24...45 && PetWallClimb.automaticChance < 0.15,"walk speed and restrained automatic climbing frequency are preserved")
        var absent = pack;absent.wallClimbPoseID = "missing"
        let fallback = PetWindowController(character:absent,defaults:defaults)
        expect(!fallback.beginWallClimb(side:.left,upward:true),"missing wall pose disables safely without treating walk art as valid")
        fallback.shutdown()
        expect(c.updateTimerCount == 1 && pack.poses.count == 45,"new wall motion retains single tick and existing runtime registrations")
        print("PASS Chinese menus, visual edges, longer walks and wall climb: \(checks-before) assertions")
    }

}
