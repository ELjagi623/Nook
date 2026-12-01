namespace Nook
{
    internal static class CharacterCatalog
    {
        public static readonly PetCharacter initial = new PetCharacter("Xiaohei") {
            footBaseline = 912.0 / 1024,
            id = "first-character",
            displayName = "罗小黑",
            defaultPose = "idle_look_up_right_01",
            poses = new[] {
                new PetPose("angry_sit_right_01", "XiaoheiAngry01", PetPoseCategory.angry) {
                    weight = 2, durationRange = new Range(1.5, 3), footBaseline = 925.0 / 1024, scale = 0.97,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.right,
                    sourceName = "angry_01.png", displayName = "斜侧端坐皱眼", primaryCategory = PetPosePrimaryCategory.emotion,
                    posture = PetPosture.sitting, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.angry, interactionRole = PetInteractionRole.angryReaction
                },
                new PetPose("angry_front_01", "XiaoheiAngry02", PetPoseCategory.angry) {
                    weight = 1, durationRange = new Range(1.5, 3), footBaseline = 916.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.right,
                    sourceName = "angry_02.png", displayName = "正面皱眼端坐卷尾", primaryCategory = PetPosePrimaryCategory.emotion,
                    posture = PetPosture.sitting, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.angry, interactionRole = PetInteractionRole.angryReaction
                },
                new PetPose("annoyed_sit_left_01", "XiaoheiAngry03", PetPoseCategory.angry) {
                    weight = 1, durationRange = new Range(1.5, 3), footBaseline = 925.0 / 1024, scale = 0.96,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.left,
                    sourceName = "angry_03.png", displayName = "左斜侧半睁眼端坐", primaryCategory = PetPosePrimaryCategory.emotion,
                    posture = PetPosture.sitting, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.annoyed, interactionRole = PetInteractionRole.angryReaction
                },
                new PetPose("angry_crouch_front_01", "XiaoheiAngry04", PetPoseCategory.angry) {
                    weight = 1, durationRange = new Range(1.5, 3), footBaseline = 925.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.right,
                    sourceName = "angry_04.png", displayName = "正面低头皱眼低伏", primaryCategory = PetPosePrimaryCategory.emotion,
                    posture = PetPosture.crouching, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.angry, interactionRole = PetInteractionRole.angryReaction
                },
                new PetPose("idle_look_up_right_01", "XiaoheiIdle01", PetPoseCategory.idle) {
                    weight = 5, durationRange = new Range(6, 15), footBaseline = 921.0 / 1024, scale = 0.95,
                    preferredProgrammaticEffect = PetProgrammaticEffect.breathing, nativeFacing = PetFacing.right,
                    sourceName = "idle_01.png", displayName = "右斜侧歪头大眼端坐", primaryCategory = PetPosePrimaryCategory.neutral,
                    posture = PetPosture.sitting, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.neutral, interactionRole = PetInteractionRole.none
                },
                new PetPose("idle_front_01", "XiaoheiIdle02", PetPoseCategory.idle) {
                    weight = 3, durationRange = new Range(6, 15), footBaseline = 922.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.floating, nativeFacing = PetFacing.right,
                    sourceName = "idle_02.png", displayName = "正面大眼并爪端坐", primaryCategory = PetPosePrimaryCategory.neutral,
                    posture = PetPosture.sitting, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.neutral, interactionRole = PetInteractionRole.none
                },
                new PetPose("idle_look_down_left_01", "XiaoheiIdle04", PetPoseCategory.idle) {
                    weight = 2, durationRange = new Range(6, 15), footBaseline = 917.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.breathing, nativeFacing = PetFacing.left,
                    sourceName = "idle_04.png", displayName = "左斜侧低头端坐", primaryCategory = PetPosePrimaryCategory.neutral,
                    posture = PetPosture.sitting, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.neutral, interactionRole = PetInteractionRole.none
                },
                new PetPose("interaction_paw_to_mouth_01", "XiaoheiInteraction01", PetPoseCategory.interaction) {
                    weight = 3, durationRange = new Range(0.5, 1.2), footBaseline = 920.0 / 1024, scale = 0.95,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.right,
                    sourceName = "interaction_01.png", displayName = "正面歪头抬爪到嘴边", primaryCategory = PetPosePrimaryCategory.interaction,
                    posture = PetPosture.sitting, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.playful, interactionRole = PetInteractionRole.clickReaction
                },
                new PetPose("dive_down_01", "XiaoheiJump01", PetPoseCategory.special) {
                    weight = 0.2, durationRange = new Range(1.5, 3), footBaseline = 946.0 / 1024, scale = 0.95,
                    preferredProgrammaticEffect = PetProgrammaticEffect.none, nativeFacing = PetFacing.right,
                    sourceName = "jump_01.png", displayName = "头下尾上的俯冲姿势", primaryCategory = PetPosePrimaryCategory.airborne,
                    posture = PetPosture.airborne, locomotionType = PetLocomotionType.jump, movementDirection = PetMovementDirection.down,
                    emotion = PetEmotion.angry, interactionRole = PetInteractionRole.dragReaction
                },
                new PetPose("fallen_spread_01", "XiaoheiLie01", PetPoseCategory.interaction) {
                    weight = 1, durationRange = new Range(0.5, 1.2), footBaseline = 910.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.left,
                    sourceName = "lie_01.png", displayName = "仰躺张嘴四肢摊开", primaryCategory = PetPosePrimaryCategory.interaction,
                    posture = PetPosture.fallen, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.surprised, interactionRole = PetInteractionRole.specialReaction
                },
                new PetPose("lie_awake_side_01", "XiaoheiLie02", PetPoseCategory.lie) {
                    weight = 3, durationRange = new Range(5, 15), footBaseline = 912.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.right,
                    sourceName = "lie_02.png", displayName = "右斜侧半睁眼低卧", primaryCategory = PetPosePrimaryCategory.rest,
                    posture = PetPosture.lying, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.bored, interactionRole = PetInteractionRole.none
                },
                new PetPose("lie_back_stretched_01", "XiaoheiLie04", PetPoseCategory.lie) {
                    weight = 1, durationRange = new Range(5, 15), footBaseline = 912.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.left,
                    sourceName = "lie_04.png", displayName = "背向横卧伸爪", primaryCategory = PetPosePrimaryCategory.orientation,
                    posture = PetPosture.backFacing, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.neutral, interactionRole = PetInteractionRole.none
                },
                new PetPose("fallen_belly_up_01", "XiaoheiLie06", PetPoseCategory.interaction) {
                    weight = 1, durationRange = new Range(0.5, 1.2), footBaseline = 912.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.right,
                    sourceName = "lie_06.png", displayName = "仰头卷肢横躺", primaryCategory = PetPosePrimaryCategory.interaction,
                    posture = PetPosture.fallen, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.playful, interactionRole = PetInteractionRole.clickReaction
                },
                new PetPose("lie_back_paws_forward_01", "XiaoheiLie07", PetPoseCategory.lie) {
                    weight = 1, durationRange = new Range(5, 15), footBaseline = 912.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.left,
                    sourceName = "lie_07.png", displayName = "背向低卧伸爪", primaryCategory = PetPosePrimaryCategory.orientation,
                    posture = PetPosture.backFacing, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.neutral, interactionRole = PetInteractionRole.none
                },
                new PetPose("lie_back_side_01", "XiaoheiLie08", PetPoseCategory.lie) {
                    weight = 1, durationRange = new Range(5, 15), footBaseline = 911.0 / 1024, scale = 1.12,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.right,
                    sourceName = "lie_08.png", displayName = "背斜侧蜷卧长尾", primaryCategory = PetPosePrimaryCategory.rest,
                    posture = PetPosture.backFacing, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.neutral, interactionRole = PetInteractionRole.none
                },
                new PetPose("emotion_crying_flat_01", "XiaoheiEmotionCryingFlat01", PetPoseCategory.special) {
                    weight = 1, durationRange = new Range(1.5, 3), footBaseline = 907.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.right,
                    sourceName = "lie_10.png", displayName = "正面泪形白眼趴卧", primaryCategory = PetPosePrimaryCategory.emotion,
                    posture = PetPosture.lying, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.sad, interactionRole = PetInteractionRole.specialReaction
                },
                new PetPose("emotion_bored_head_01", "XiaoheiEmotionBoredHead01", PetPoseCategory.misc) {
                    weight = 1, durationRange = new Range(1.5, 3), footBaseline = 907.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.right,
                    sourceName = "misc_01.png", displayName = "正面被捆住", primaryCategory = PetPosePrimaryCategory.special,
                    posture = PetPosture.restrained, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.unknown, interactionRole = PetInteractionRole.none, isFullBody = false
                },
                new PetPose("crouch_annoyed_01", "XiaoheiCrouchAnnoyed01", PetPoseCategory.special) {
                    weight = 1, durationRange = new Range(1.5, 3), footBaseline = 908.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.left,
                    sourceName = "misc_02.png", displayName = "左斜侧半睁眼蜷身弯尾", primaryCategory = PetPosePrimaryCategory.emotion,
                    posture = PetPosture.crouching, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.annoyed, interactionRole = PetInteractionRole.none
                },
                new PetPose("run_left_airborne_01", "XiaoheiRun01", PetPoseCategory.move) {
                    weight = 0.3, durationRange = new Range(1.5, 3), footBaseline = 808.0 / 1024, scale = 1.25,
                    preferredProgrammaticEffect = PetProgrammaticEffect.breathing, nativeFacing = PetFacing.left,
                    sourceName = "run_01.png", displayName = "左右行走姿态（侧面）", primaryCategory = PetPosePrimaryCategory.locomotion,
                    posture = PetPosture.standing, locomotionType = PetLocomotionType.walk, movementDirection = PetMovementDirection.left,
                    emotion = PetEmotion.neutral, interactionRole = PetInteractionRole.none, preferredSpeedRange = new Range(24, 36)
                },
                new PetPose("sit_look_left_01", "XiaoheiSit03", PetPoseCategory.sit) {
                    weight = 3, durationRange = new Range(4, 12), footBaseline = 912.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.left,
                    sourceName = "sit_03.png", displayName = "左斜侧端坐直长尾", primaryCategory = PetPosePrimaryCategory.rest,
                    posture = PetPosture.sitting, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.neutral, interactionRole = PetInteractionRole.none
                },
                new PetPose("sit_ears_tilted_01", "XiaoheiSit04", PetPoseCategory.sit) {
                    weight = 3, durationRange = new Range(4, 12), footBaseline = 918.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.left,
                    sourceName = "sit_04.png", displayName = "左斜侧大眼垂耳端坐", primaryCategory = PetPosePrimaryCategory.rest,
                    posture = PetPosture.sitting, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.neutral, interactionRole = PetInteractionRole.none
                },
                new PetPose("sit_curled_tail_01", "XiaoheiSit05", PetPoseCategory.sit) {
                    weight = 1, durationRange = new Range(4, 12), footBaseline = 937.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.left,
                    sourceName = "sit_05.png", displayName = "左斜侧大眼端坐环尾", primaryCategory = PetPosePrimaryCategory.rest,
                    posture = PetPosture.sitting, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.neutral, interactionRole = PetInteractionRole.none
                },
                new PetPose("sleep_curled_01", "XiaoheiSleep01", PetPoseCategory.sleep) {
                    weight = 3, durationRange = new Range(10, 30), footBaseline = 911.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.slowBreathing, nativeFacing = PetFacing.left,
                    sourceName = "sleep_01.png", displayName = "左斜侧闭眼收爪低卧", primaryCategory = PetPosePrimaryCategory.sleep,
                    posture = PetPosture.lying, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.sleepy, interactionRole = PetInteractionRole.none
                },
                new PetPose("sleep_side_curled_01", "XiaoheiSleepSideCurled01", PetPoseCategory.sleep) {
                    weight = 1, durationRange = new Range(10, 30), footBaseline = 911.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.slowBreathing, nativeFacing = PetFacing.left,
                    sourceName = "sleep_02.png", displayName = "左斜侧闭眼蜷身长尾", primaryCategory = PetPosePrimaryCategory.sleep,
                    posture = PetPosture.lying, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.sleepy, interactionRole = PetInteractionRole.none
                },
                new PetPose("sleep_prone_01", "XiaoheiSleepProne01", PetPoseCategory.sleep) {
                    weight = 1, durationRange = new Range(10, 30), footBaseline = 907.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.slowBreathing, nativeFacing = PetFacing.left,
                    sourceName = "sleep_03.png", displayName = "左斜侧闭眼枕爪趴卧", primaryCategory = PetPosePrimaryCategory.sleep,
                    posture = PetPosture.lying, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.sleepy, interactionRole = PetInteractionRole.none
                },
                new PetPose("emotion_shout_front_01", "XiaoheiEmotionShoutFront01", PetPoseCategory.angry) {
                    weight = 0.3, durationRange = new Range(1.5, 3), footBaseline = 911.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.right,
                    sourceName = "special_01.png", displayName = "正面尖牙大张嘴半身", primaryCategory = PetPosePrimaryCategory.emotion,
                    posture = PetPosture.headOnly, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.angry, interactionRole = PetInteractionRole.angryReaction, isFullBody = false
                },
                new PetPose("turn_back_bust_01", "XiaoheiTurnBackBust01", PetPoseCategory.special) {
                    weight = 0.3, durationRange = new Range(1.5, 3), footBaseline = 912.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.right,
                    sourceName = "special_03.png", displayName = "背身照（半身）", primaryCategory = PetPosePrimaryCategory.orientation,
                    posture = PetPosture.backFacing, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.neutral, interactionRole = PetInteractionRole.none, isFullBody = false
                },
                new PetPose("emotion_annoyed_sweat_01", "XiaoheiEmotionAnnoyedSweat01", PetPoseCategory.special) {
                    weight = 0.3, durationRange = new Range(1.5, 3), footBaseline = 912.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.left,
                    sourceName = "special_04.png", displayName = "半睁眼额头汗滴半身", primaryCategory = PetPosePrimaryCategory.emotion,
                    posture = PetPosture.headOnly, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.annoyed, interactionRole = PetInteractionRole.specialReaction, isFullBody = false
                },
                new PetPose("emotion_shout_side_01", "XiaoheiEmotionShoutSide01", PetPoseCategory.angry) {
                    weight = 0.3, durationRange = new Range(1.5, 3), footBaseline = 912.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.right,
                    sourceName = "special_05.png", displayName = "斜前方抬爪尖牙张嘴半身", primaryCategory = PetPosePrimaryCategory.emotion,
                    posture = PetPosture.headOnly, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.angry, interactionRole = PetInteractionRole.angryReaction, isFullBody = false
                },
                new PetPose("turn_back_seated_01", "XiaoheiTurn01", PetPoseCategory.special) {
                    weight = 0.5, durationRange = new Range(1.5, 3), footBaseline = 911.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.right,
                    sourceName = "turn_01.png", displayName = "背身照（坐姿）", primaryCategory = PetPosePrimaryCategory.orientation,
                    posture = PetPosture.backFacing, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.neutral, interactionRole = PetInteractionRole.none
                },
                new PetPose("walk_down_left_01", "XiaoheiWalk01", PetPoseCategory.angry) {
                    weight = 1, durationRange = new Range(2, 4), footBaseline = 916.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.tremble, nativeFacing = PetFacing.left,
                    sourceName = "walk_01.png", displayName = "战斗姿态", primaryCategory = PetPosePrimaryCategory.emotion,
                    posture = PetPosture.standing, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.angry, interactionRole = PetInteractionRole.angryReaction
                },
                new PetPose("hop_down_left_01", "XiaoheiWalk02", PetPoseCategory.move) {
                    weight = 0.5, durationRange = new Range(1.5, 3), footBaseline = 924.0 / 1024, scale = 1.05,
                    preferredProgrammaticEffect = PetProgrammaticEffect.breathing, nativeFacing = PetFacing.left,
                    sourceName = "walk_02.png", displayName = "上下行走姿态（斜前视角）", primaryCategory = PetPosePrimaryCategory.locomotion,
                    posture = PetPosture.standing, locomotionType = PetLocomotionType.walk, movementDirection = PetMovementDirection.down, movementDirections = new[] { PetMovementDirection.up, PetMovementDirection.down },
                    emotion = PetEmotion.neutral, interactionRole = PetInteractionRole.none, preferredSpeedRange = new Range(24, 36)
                },
                new PetPose("interaction_paw_raise_01", "XiaoheiInteractionPawRaise01", PetPoseCategory.interaction) {
                    weight = 1, durationRange = new Range(0.5, 1.2), footBaseline = 921.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.left,
                    sourceName = "interaction_02.png", displayName = "左斜侧抬爪张嘴坐姿", primaryCategory = PetPosePrimaryCategory.interaction,
                    posture = PetPosture.sitting, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.playful, interactionRole = PetInteractionRole.clickReaction
                },
                new PetPose("interaction_stretch_on_mat_01", "XiaoheiInteractionStretchOnMat01", PetPoseCategory.interaction) {
                    weight = 1, durationRange = new Range(0.5, 1.2), footBaseline = 912.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.right,
                    sourceName = "interaction_03.png", displayName = "垫子上拱背张嘴伸展", primaryCategory = PetPosePrimaryCategory.interaction,
                    posture = PetPosture.crouching, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.angry, interactionRole = PetInteractionRole.angryReaction
                },
                new PetPose("jump_forward_spread_01", "XiaoheiJumpForwardSpread01", PetPoseCategory.special) {
                    weight = 1, durationRange = new Range(1.5, 3), footBaseline = 1024.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.none, nativeFacing = PetFacing.right,
                    sourceName = "jump_02.png", displayName = "正面大眼展肢低伏", primaryCategory = PetPosePrimaryCategory.airborne,
                    posture = PetPosture.airborne, locomotionType = PetLocomotionType.jump, movementDirection = PetMovementDirection.any,
                    emotion = PetEmotion.neutral, interactionRole = PetInteractionRole.dragReaction
                },
                new PetPose("airborne_crying_01", "XiaoheiAirborneCrying01", PetPoseCategory.move) {
                    weight = 1, durationRange = new Range(1.5, 3), footBaseline = 769.0 / 1024, scale = 1.3,
                    preferredProgrammaticEffect = PetProgrammaticEffect.breathing, nativeFacing = PetFacing.right,
                    sourceName = "jump_03.png", displayName = "惨兮兮地跑开", primaryCategory = PetPosePrimaryCategory.locomotion,
                    posture = PetPosture.standing, locomotionType = PetLocomotionType.run, movementDirection = PetMovementDirection.any,
                    emotion = PetEmotion.sad, interactionRole = PetInteractionRole.none
                },
                new PetPose("lie_awake_bored_01", "XiaoheiLieAwakeBored01", PetPoseCategory.lie) {
                    weight = 1, durationRange = new Range(5, 15), footBaseline = 909.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.right,
                    sourceName = "lie_03.png", displayName = "右斜侧横眼低趴", primaryCategory = PetPosePrimaryCategory.emotion,
                    posture = PetPosture.lying, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.bored, interactionRole = PetInteractionRole.none
                },
                new PetPose("interaction_flattened_01", "XiaoheiInteractionFlattened01", PetPoseCategory.misc) {
                    weight = 1, durationRange = new Range(0.5, 1.2), footBaseline = 909.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.right,
                    sourceName = "lie_05.png", displayName = "斜侧被捆住", primaryCategory = PetPosePrimaryCategory.special,
                    posture = PetPosture.restrained, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.unknown, interactionRole = PetInteractionRole.none
                },
                new PetPose("lie_drowsy_on_mat_01", "XiaoheiLieDrowsyOnMat01", PetPoseCategory.lie) {
                    weight = 1, durationRange = new Range(5, 15), footBaseline = 908.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.left,
                    sourceName = "lie_09.png", displayName = "垫子上半睁眼低卧", primaryCategory = PetPosePrimaryCategory.rest,
                    posture = PetPosture.lying, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.sleepy, interactionRole = PetInteractionRole.none
                },
                new PetPose("sit_look_up_front_01", "XiaoheiSitLookUpFront01", PetPoseCategory.sit) {
                    weight = 1, durationRange = new Range(4, 12), footBaseline = 920.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.right,
                    sourceName = "sit_01.png", displayName = "正面仰头双脚展开坐姿", primaryCategory = PetPosePrimaryCategory.rest,
                    posture = PetPosture.sitting, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.neutral, interactionRole = PetInteractionRole.none
                },
                new PetPose("sit_paws_together_01", "XiaoheiSitPawsTogether01", PetPoseCategory.sit) {
                    weight = 1, durationRange = new Range(4, 12), footBaseline = 921.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.left,
                    sourceName = "sit_02.png", displayName = "正面偏斜侧展开后脚坐姿", primaryCategory = PetPosePrimaryCategory.rest,
                    posture = PetPosture.sitting, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.neutral, interactionRole = PetInteractionRole.none
                },
                new PetPose("idle_look_up_01", "XiaoheiIdleLookUp01", PetPoseCategory.idle) {
                    weight = 1, durationRange = new Range(6, 15), footBaseline = 947.0 / 1024, scale = 0.93,
                    preferredProgrammaticEffect = PetProgrammaticEffect.breathing, nativeFacing = PetFacing.right,
                    sourceName = "sit_06.png", displayName = "正面仰头大眼卷尾坐姿", primaryCategory = PetPosePrimaryCategory.neutral,
                    posture = PetPosture.sitting, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.neutral, interactionRole = PetInteractionRole.none
                },
                new PetPose("sit_head_tilt_on_mat_01", "XiaoheiSitHeadTiltOnMat01", PetPoseCategory.sit) {
                    weight = 1, durationRange = new Range(4, 12), footBaseline = 908.0 / 1024, scale = 0.96,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.right,
                    sourceName = "sit_07.png", displayName = "黄色垫子上歪头端坐", primaryCategory = PetPosePrimaryCategory.rest,
                    posture = PetPosture.sitting, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.neutral, interactionRole = PetInteractionRole.none
                },
                new PetPose("sleep_on_mat_01", "XiaoheiSleepOnMat01", PetPoseCategory.sleep) {
                    weight = 1, durationRange = new Range(10, 30), footBaseline = 909.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.slowBreathing, nativeFacing = PetFacing.left,
                    sourceName = "sleep_04.png", displayName = "黄色垫子上闭眼趴卧", primaryCategory = PetPosePrimaryCategory.sleep,
                    posture = PetPosture.lying, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.sleepy, interactionRole = PetInteractionRole.none
                },
                new PetPose("look_up_bust_01", "XiaoheiLookUpBust01", PetPoseCategory.special) {
                    weight = 0.3, durationRange = new Range(1.5, 3), footBaseline = 912.0 / 1024, scale = 1,
                    preferredProgrammaticEffect = PetProgrammaticEffect.subtleBreathing, nativeFacing = PetFacing.right,
                    sourceName = "special_02.png", displayName = "仰头大眼垂耳半身", primaryCategory = PetPosePrimaryCategory.neutral,
                    posture = PetPosture.headOnly, locomotionType = PetLocomotionType.none, movementDirection = PetMovementDirection.none,
                    emotion = PetEmotion.neutral, interactionRole = PetInteractionRole.none, isFullBody = false
                },
            },
            behaviorOptions = new[] {
                new PetBehaviorOption(PetBehavior.idle, 45), new PetBehaviorOption(PetBehavior.turn, 10),
                new PetBehaviorOption(PetBehavior.walk, 20), new PetBehaviorOption(PetBehavior.sit, 20),
                new PetBehaviorOption(PetBehavior.lie, 7), new PetBehaviorOption(PetBehavior.sleep, 3),
                new PetBehaviorOption(PetBehavior.special, 5)
            },
            // Crying travel is contextual. Run remains available for manual preview.
            behaviorSequences = PetBehaviorSequence.createDefaults(runWeight: 0),
            throwRecoveryPoseIDs = new[] { "lie_back_stretched_01", "fallen_belly_up_01",
                "lie_back_paws_forward_01", "lie_back_side_01" },
            wallClimbPoseID = "jump_forward_spread_01"
        };
    }
}
