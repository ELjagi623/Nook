using System;
using System.Collections.Generic;
using System.Linq;
using System.Reflection;

namespace Nook
{
    static class SelfTests
    {
        private static int assertions;
        private static readonly CGRect Frame = new CGRect(0, 0, 1600, 860);

        private sealed class TestDesktop : IPetDesktop
        {
            public CGRect[] VisibleFrames { get { return new[] { Frame }; } }
            public CGRect MainFrame { get { return Frame; } }
            public CGRect ScreenFrame(CGPoint position) { return Frame; }
            public void MoveTo(CGPoint origin) { }
            public void Show() { }
            public void Hide() { }
            public void Quit() { }
        }

        internal static int Run()
        {
            try
            {
                var desktop = new TestDesktop();
                var store = new PetPositionStore(persistent: false);
                var controller = new PetWindowController(CharacterCatalog.initial, desktop, store, () => 0.5);
                using (controller.animator)
                {
                    checkAssetsAndMenu(controller);
                    checkMovement(controller);
                    checkChoreography(controller);
                    checkEdges(controller);
                    checkThrow(controller, height: 5, dx: 420, dy: -30, expected: PetThrowLandingStrength.light);
                    checkThrow(controller, height: 420, dx: 950, dy: -450, expected: PetThrowLandingStrength.heavy);
                    checkSoak(controller);
                    controller.resetPosition();
                    controller.setPaused(true);
                    tick(controller, 1);
                    expect(!controller.needsTick, "paused idle stops update timer");
                    controller.interact();
                    tick(controller, 2);
                    controller.advancePausedClock(9);
                    expect(controller.rhythm.clickCount == 0 && !controller.needsTick, "dormant pause preserves wall-clock click decay");
                    controller.shutdown();
                    var restored = new PetWindowController(CharacterCatalog.initial, desktop, store);
                    using (restored.animator)
                    {
                        expect(restored.isPaused && restored.origin == controller.origin, "pause and position resume on restart");
                        expect(restored.animator.currentPose.id == restored.animator.defaultPose.id, "pose resets on restart");
                        restored.shutdown();
                    }
                    store.save(new CGPoint(100000, 100000), false);
                    expect(!store.restoredOrigin(desktop.VisibleFrames, PetWindowController.Size,
                        controller.animator.visibleRect(PetWindowController.Size)).HasValue, "offscreen stored coordinates are rejected");
                }
                Console.WriteLine("PASS: {0} assertions (assets, menu, movement, behavior, drop, throw, persistence)", assertions);
                return 0;
            }
            catch (Exception error)
            {
                Console.Error.WriteLine("FAIL after {0} assertions: {1}", assertions, error);
                return 1;
            }
        }

        private static void expect(bool condition, string description)
        {
            assertions += 1;
            if (!condition) throw new InvalidOperationException(description);
        }

        private static void tick(PetWindowController c, double duration)
        {
            for (var i = 0; i < (int)Math.Ceiling(duration * 120); i++) c.advance(1.0 / 120);
        }

        private static void checkAssetsAndMenu(PetWindowController c)
        {
            var animator = c.animator;
            var assets = Assembly.GetExecutingAssembly().GetManifestResourceNames().Where(n => n.EndsWith(".png")).ToArray();
            expect(assets.Length == 49 && assets.Distinct().Count() == 49, "49 original production resources");
            expect(animator.availablePoses.Length == 45 && animator.defaultPose != null, "45 active poses and default present");
            expect(animator.availablePoses.Select(p => p.id).Distinct().Count() == 45, "active IDs are unique");
            expect(CharacterCatalog.initial.behaviorSequences.Length == 17, "all behavior chains are defined");
            var menu = c.contextMenu();
            expect(menu.Select(m => m.title).SequenceEqual(new[] { "暂停", "互动", "行走", "跑动", "动作", "进阶",
                null, "召回到主屏", "退出 Nook" }), "right-click menu order");
            menu[0].action();
            var resume = c.contextMenu()[0];
            expect(c.isPaused && resume.title == "继续" && resume.enabled, "pause menu switches to resume");
            resume.action();
            expect(!c.isPaused && c.contextMenu()[0].title == "暂停", "resume menu switches to pause");

            var advanced = menu.Single(m => m.title == "进阶").children;
            var directions = advanced.Single(m => m.title == "八向行走").children;
            expect(directions.Select(m => m.title).SequenceEqual(PetMovementDirections.compass.Select(d => d.menuTitle())),
                "eight movement menu commands");
            expect(advanced.Single(m => m.title == "走到屏幕边缘").children.Count == 4, "four edge commands");
            expect(advanced.Single(m => m.title == "调试行为").children.Count == 10, "debug behavior commands");
            var climb = advanced.Single(m => m.title == "爬墙").children;
            expect(climb.Count == 6 && !climb[0].enabled, "wall menu and original art notice");
            var actions = menu.Single(m => m.title == "动作").children;
            var previews = actions.Single(m => m.title == "姿势预览").children;
            expect(previews.Sum(m => m.children.Count) == 45, "45 actual items in preview menu");
            foreach (var pose in animator.availablePoses)
            {
                c.previewPose(pose.id);
                expect(animator.currentPose.id == pose.id, "preview reflects " + pose.id);
                var outline = animator.visibleRect(PetWindowController.Size);
                expect(Geometry.hasArea(outline) && outline.width <= 180 && outline.height <= 180, "visible outline " + pose.id);
            }
            c.resetPosition();
            c.previewPose(animator.availablePoses.First(p => p.id != animator.currentPose.id).id);
            expect(animator.previousSprite.HasValue && animator.transitionProgress == 0, "crossfade starts");
            tick(c, 0.06);
            expect(animator.transitionProgress > 0 && animator.transitionProgress < 1, "crossfade interpolates");
            tick(c, 0.08);
            expect(!animator.previousSprite.HasValue, "crossfade releases prior sprite");
        }

        private static void relocate(PetWindowController c, CGPoint destination)
        {
            c.resetPosition();
            var point = new CGPoint(Frame.midX, Frame.midY);
            var release = new CGPoint(point.x + destination.x - c.origin.x, point.y + destination.y - c.origin.y);
            c.pointerDown(point, 100);
            c.pointerDragged(release, 100.2);
            c.pointerUp(release, 100.7);
            tick(c, PetLocomotion.recoveryDuration + 0.15);
        }

        private static void checkMovement(PetWindowController c)
        {
            foreach (var direction in PetMovementDirections.compass)
            {
                relocate(c, new CGPoint(600, 300));
                var start = c.origin;
                expect(c.beginLocomotion(direction: direction, manual: true, speedUnit: 0.5), "move starts " + direction);
                tick(c, 1);
                var vector = direction.unitVector();
                expect((c.origin.x - start.x) * vector.dx + (c.origin.y - start.y) * vector.dy > 20,
                    "actual travel follows " + direction);
                expect(c.locomotion.direction == direction && c.locomotionMatch.HasValue, "resolved movement pose " + direction);
            }
            relocate(c, new CGPoint(600, 300));
            expect(c.beginLocomotion(PetLocomotionType.run, PetMovementDirection.right, manual: true, speedUnit: 0.5), "manual run starts");
            expect(c.animator.currentPose.sourceName == "jump_03.png", "manual run uses crying run pose");
            tick(c, 10);
            expect(!c.locomotion.isActive, "run arrives and stops");
        }

        private static void checkChoreography(PetWindowController c)
        {
            relocate(c, new CGPoint(640, 350));
            expect(c.startSequence(PetSequenceID.sleep, PetSequenceTrigger.manual, 0), "manual sleep starts");
            expect(PetPoseQuery.lieAwake.matches(c.animator.currentPose), "lies awake first");
            tick(c, 8.1);
            expect(c.actionCategory == PetPoseCategory.sleep && PetPoseQuery.sleep.matches(c.animator.currentPose), "sleep phase follows");
            expect(!c.beginLocomotion(manual: true), "sleep blocks walking");
            c.interact();
            expect(c.activeSequenceID == PetSequenceID.clickWake && c.rhythm.isCooling(PetSequenceID.sleep), "click wake and sleep cooldown");
            tick(c, 4);
            expect(!c.sequencePlayer.isActive && c.actionCategory == PetPoseCategory.idle, "wake returns to idle");
            foreach (var impulse in new[] { PetSequenceID.pounce, PetSequenceID.dive })
            {
                relocate(c, new CGPoint(640, 350));
                expect(c.startSequence(impulse, PetSequenceTrigger.manual, 0), "starts " + impulse);
                tick(c, 0.42);
                expect(c.physics.isActive && c.physicsSource == PetWindowController.PhysicsSource.specialImpulse, "impulse physics " + impulse);
                tick(c, 6);
                expect(!c.physics.isActive && !c.sequencePlayer.isActive, "finishes " + impulse);
            }
            relocate(c, new CGPoint(640, 350));
            tick(c, 8.1);
            for (var i = 0; i < 4; i++) c.interact();
            expect(c.activeSequenceID == PetSequenceID.angry, "four closely spaced clicks reach angry");
            c.interact(new CGPoint(c.origin.x + 130, c.origin.y + 80));
            expect(c.activeSequenceID == PetSequenceID.flee && c.locomotion.isActive && c.animator.currentPose.sourceName == "jump_03.png", "angry click starts cry-run");
            var token = c.sequencePlayer.generation;
            c.interact();
            expect(c.sequencePlayer.generation == token, "repeated click does not restart cry-run");
            var before = c.origin;
            c.setPaused(true);
            tick(c, 1);
            expect(c.origin == before && c.sequencePlayer.generation == token, "pause freezes active cry-run");
            c.setPaused(false);
            tick(c, 0.5);
            expect(c.origin != before, "resume resumes cry-run");
            c.resetPosition();
        }

        private static void checkEdges(PetWindowController c)
        {
            foreach (var direction in new[] { PetMovementDirection.left, PetMovementDirection.right, PetMovementDirection.up, PetMovementDirection.down })
            {
                relocate(c, new CGPoint(600, 300));
                expect(c.beginLocomotion(direction: direction, manual: true, toEdge: true), "edge action starts " + direction);
                for (var i = 0; i < 10800 && c.locomotion.isActive; i++) c.advance(1.0 / 120);
                var outline = c.animator.visibleRect(PetWindowController.Size).offsetBy(c.origin.x, c.origin.y);
                var gap = direction == PetMovementDirection.left ? outline.minX - Frame.minX :
                    direction == PetMovementDirection.right ? Frame.maxX - outline.maxX :
                    direction == PetMovementDirection.up ? Frame.maxY - outline.maxY : outline.minY - Frame.minY;
                expect(!c.locomotion.isActive && gap >= -1 && gap <= 30, "reaches the visible edge " + direction);
            }
            foreach (var side in new[] { PetWallSide.left, PetWallSide.right })
            {
                var lower = new CGRect(side == PetWallSide.left ? 4 : Frame.maxX - 84, 18, 80, 60);
                expect(PetEdgePlacementPolicy.bottomCornerSide(lower, Frame) == side, "inclusive bottom corner threshold");
                expect(!PetEdgePlacementPolicy.bottomCornerSide(lower.offsetBy(0, 0.01), Frame).HasValue, "above corner threshold");
                place(c, side, 4);
                expect(c.wallClimb == null && !c.physics.isActive && c.activeSequenceID == PetSequenceID.recovery, "gentle corner sits");
                var pose = c.animator.currentPose;
                var facing = side == PetWallSide.left ? PetFacing.right : PetFacing.left;
                expect(pose.posture == PetPosture.sitting && (int)pose.nativeFacing * c.animator.mirrorScale == (int)facing, "corner faces inward");
                tick(c, 0.8);
                expect(!c.sequencePlayer.isActive && c.animator.currentPose.id == pose.id, "corner keeps the same seated image");
                c.setPaused(true);
                place(c, side, 4);
                var cornerRemaining = c.sequencePlayer.remaining;
                tick(c, 1);
                expect(c.sequencePlayer.remaining == cornerRemaining && !c.needsTick, "paused corner feedback settles and stops updates");
                c.setPaused(false);
                place(c, side, 100);
                expect(c.wallClimb != null && c.wallClimb.isPlaced && c.wallClimb.phase == PetWallClimb.Phase.holding, "gentle raised edge hangs");
                var remaining = c.wallClimb.remaining;
                c.setPaused(true);
                tick(c, 1);
                expect(c.wallClimb.remaining == remaining, "pause freezes wall hold");
                c.setPaused(false);
                tick(c, remaining + 0.2);
                expect(c.wallClimb == null && c.animator.currentPose.posture == PetPosture.sitting, "hold ends by sitting");
                relocate(c, new CGPoint(side == PetWallSide.left ? 40 : 1380, 310));
                expect(c.beginWallClimb(side, true), "manual wall climb starts on " + side);
                tick(c, 12);
                expect(c.animator.wallRotation != 0 || c.wallClimb == null, "climb mounts and recovers");
                c.finishWallClimb(immediately: true);
                expect(c.wallClimb == null && c.animator.wallRotation == 0, "stop climb resets wall rotation");
            }
        }

        private static void place(PetWindowController c, PetWallSide side, double bottomGap)
        {
            c.resetPosition();
            c.previewPose("idle_look_down_left_01");
            tick(c, 0.2);
            var outline = c.animator.visibleRect(PetWindowController.Size);
            var x = side == PetWallSide.left ? Frame.minX + 4 - outline.minX : Frame.maxX - 4 - outline.maxX;
            var y = Frame.minY + bottomGap - outline.minY;
            var point = new CGPoint(Frame.midX, Frame.midY);
            var release = new CGPoint(point.x + x - c.origin.x, point.y + y - c.origin.y);
            c.pointerDown(point, 200);
            c.pointerDragged(release, 200.3);
            c.pointerUp(release, 200.9);
        }

        private static void checkThrow(PetWindowController c, double height, double dx, double dy, PetThrowLandingStrength expected)
        {
            relocate(c, new CGPoint(620, height - 20));
            var point = new CGPoint(800, 430);
            c.pointerDown(point, 300);
            c.pointerUp(new CGPoint(point.x + dx * 0.04, point.y + dy * 0.04), 300.04);
            expect(c.physics.isActive && c.physicsSource == PetWindowController.PhysicsSource.userThrow, "fast drag throws");
            expect(!c.throwLandingStrength.HasValue && c.throwBounds.HasValue, "contact decides intensity, not release");
            var floor = c.throwBounds.Value.originRange.minY;
            string locked = null;
            for (var i = 0; i < 1800 && c.physics.isActive; i++)
            {
                c.advance(1.0 / 120);
                expect(c.throwBounds.Value.originRange.minY == floor, "throw floor stays fixed");
                if (c.physics.isActive && c.throwLandingStrength.HasValue)
                {
                    if (locked == null) locked = c.lockedLandingPoseID;
                    expect(c.animator.currentPose.id == locked && c.landingFeedbackCount == 1, "first landing pose locks until settled");
                }
            }
            expect(!c.physics.isActive && c.throwLandingStrength == expected && c.landingFeedbackCount == 1 &&
                c.throwRecoveryCount == 1 && c.throwLandingImpact.HasValue, "one " + expected + " landing and recovery");
            if (expected == PetThrowLandingStrength.heavy)
                expect(CharacterCatalog.initial.throwRecoveryPoseIDs.Contains(c.animator.currentPose.id), "heavy landing uses approved rest pose");
            tick(c, 10);
            expect(!c.sequencePlayer.isActive && c.actionCategory == PetPoseCategory.idle, "throw recovers to idle");
        }

        private static void checkSoak(PetWindowController c)
        {
            c.resetPosition();
            for (var second = 0; second < 600; second++)
            {
                tick(c, 1);
                expect(Geometry.isFinite(c.origin) && c.animator.currentPose != null &&
                    !(c.physics.isActive && c.locomotion.isActive), "10-minute simulated run preserves finite state and exclusive motion");
            }
        }
    }
}
