import Foundation

enum CharacterCatalog {
    static let initial = PetCharacter(
        assetName: "Xiaohei", footBaseline: 912.0 / 1024,
        id: "first-character", displayName: "罗小黑", defaultPose: "idle_look_up_right_01",
        poses: [
            PetPose(
                id: "angry_sit_right_01", imageName: "XiaoheiAngry01", category: .angry,
                weight: 2, durationRange: 1.5...3, footBaseline: 925.0 / 1024, scale: 0.97,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .right,
                sourceName: "angry_01.png", displayName: "斜侧端坐皱眼", primaryCategory: .emotion,
                posture: .sitting, locomotionType: .none, movementDirection: .none,
                emotion: .angry, interactionRole: .angryReaction
            ),
            PetPose(
                id: "angry_front_01", imageName: "XiaoheiAngry02", category: .angry,
                weight: 1, durationRange: 1.5...3, footBaseline: 916.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .right,
                sourceName: "angry_02.png", displayName: "正面皱眼端坐卷尾", primaryCategory: .emotion,
                posture: .sitting, locomotionType: .none, movementDirection: .none,
                emotion: .angry, interactionRole: .angryReaction
            ),
            PetPose(
                id: "annoyed_sit_left_01", imageName: "XiaoheiAngry03", category: .angry,
                weight: 1, durationRange: 1.5...3, footBaseline: 925.0 / 1024, scale: 0.96,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .left,
                sourceName: "angry_03.png", displayName: "左斜侧半睁眼端坐", primaryCategory: .emotion,
                posture: .sitting, locomotionType: .none, movementDirection: .none,
                emotion: .annoyed, interactionRole: .angryReaction
            ),
            PetPose(
                id: "angry_crouch_front_01", imageName: "XiaoheiAngry04", category: .angry,
                weight: 1, durationRange: 1.5...3, footBaseline: 925.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .right,
                sourceName: "angry_04.png", displayName: "正面低头皱眼低伏", primaryCategory: .emotion,
                posture: .crouching, locomotionType: .none, movementDirection: .none,
                emotion: .angry, interactionRole: .angryReaction
            ),
            PetPose(
                id: "idle_look_up_right_01", imageName: "XiaoheiIdle01", category: .idle,
                weight: 5, durationRange: 6...15, footBaseline: 921.0 / 1024, scale: 0.95,
                preferredProgrammaticEffect: .breathing, nativeFacing: .right,
                sourceName: "idle_01.png", displayName: "右斜侧歪头大眼端坐", primaryCategory: .neutral,
                posture: .sitting, locomotionType: .none, movementDirection: .none,
                emotion: .neutral, interactionRole: .none
            ),
            PetPose(
                id: "idle_front_01", imageName: "XiaoheiIdle02", category: .idle,
                weight: 3, durationRange: 6...15, footBaseline: 922.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .floating, nativeFacing: .right,
                sourceName: "idle_02.png", displayName: "正面大眼并爪端坐", primaryCategory: .neutral,
                posture: .sitting, locomotionType: .none, movementDirection: .none,
                emotion: .neutral, interactionRole: .none
            ),
            PetPose(
                id: "idle_look_down_left_01", imageName: "XiaoheiIdle04", category: .idle,
                weight: 2, durationRange: 6...15, footBaseline: 917.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .breathing, nativeFacing: .left,
                sourceName: "idle_04.png", displayName: "左斜侧低头端坐", primaryCategory: .neutral,
                posture: .sitting, locomotionType: .none, movementDirection: .none,
                emotion: .neutral, interactionRole: .none
            ),
            PetPose(
                id: "interaction_paw_to_mouth_01", imageName: "XiaoheiInteraction01", category: .interaction,
                weight: 3, durationRange: 0.5...1.2, footBaseline: 920.0 / 1024, scale: 0.95,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .right,
                sourceName: "interaction_01.png", displayName: "正面歪头抬爪到嘴边", primaryCategory: .interaction,
                posture: .sitting, locomotionType: .none, movementDirection: .none,
                emotion: .playful, interactionRole: .clickReaction
            ),
            PetPose(
                id: "dive_down_01", imageName: "XiaoheiJump01", category: .special,
                weight: 0.2, durationRange: 1.5...3, footBaseline: 946.0 / 1024, scale: 0.95,
                preferredProgrammaticEffect: .none, nativeFacing: .right,
                sourceName: "jump_01.png", displayName: "头下尾上的俯冲姿势", primaryCategory: .airborne,
                posture: .airborne, locomotionType: .jump, movementDirection: .down,
                emotion: .angry, interactionRole: .dragReaction
            ),
            PetPose(
                id: "fallen_spread_01", imageName: "XiaoheiLie01", category: .interaction,
                weight: 1, durationRange: 0.5...1.2, footBaseline: 910.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .left,
                sourceName: "lie_01.png", displayName: "仰躺张嘴四肢摊开", primaryCategory: .interaction,
                posture: .fallen, locomotionType: .none, movementDirection: .none,
                emotion: .surprised, interactionRole: .specialReaction
            ),
            PetPose(
                id: "lie_awake_side_01", imageName: "XiaoheiLie02", category: .lie,
                weight: 3, durationRange: 5...15, footBaseline: 912.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .right,
                sourceName: "lie_02.png", displayName: "右斜侧半睁眼低卧", primaryCategory: .rest,
                posture: .lying, locomotionType: .none, movementDirection: .none,
                emotion: .bored, interactionRole: .none
            ),
            PetPose(
                id: "lie_back_stretched_01", imageName: "XiaoheiLie04", category: .lie,
                weight: 1, durationRange: 5...15, footBaseline: 912.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .left,
                sourceName: "lie_04.png", displayName: "背向横卧伸爪", primaryCategory: .orientation,
                posture: .backFacing, locomotionType: .none, movementDirection: .none,
                emotion: .neutral, interactionRole: .none
            ),
            PetPose(
                id: "fallen_belly_up_01", imageName: "XiaoheiLie06", category: .interaction,
                weight: 1, durationRange: 0.5...1.2, footBaseline: 912.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .right,
                sourceName: "lie_06.png", displayName: "仰头卷肢横躺", primaryCategory: .interaction,
                posture: .fallen, locomotionType: .none, movementDirection: .none,
                emotion: .playful, interactionRole: .clickReaction
            ),
            PetPose(
                id: "lie_back_paws_forward_01", imageName: "XiaoheiLie07", category: .lie,
                weight: 1, durationRange: 5...15, footBaseline: 912.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .left,
                sourceName: "lie_07.png", displayName: "背向低卧伸爪", primaryCategory: .orientation,
                posture: .backFacing, locomotionType: .none, movementDirection: .none,
                emotion: .neutral, interactionRole: .none
            ),
            PetPose(
                id: "lie_back_side_01", imageName: "XiaoheiLie08", category: .lie,
                weight: 1, durationRange: 5...15, footBaseline: 911.0 / 1024, scale: 1.12,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .right,
                sourceName: "lie_08.png", displayName: "背斜侧蜷卧长尾", primaryCategory: .rest,
                posture: .backFacing, locomotionType: .none, movementDirection: .none,
                emotion: .neutral, interactionRole: .none
            ),
            PetPose(
                id: "emotion_crying_flat_01", imageName: "XiaoheiEmotionCryingFlat01", category: .special,
                weight: 1, durationRange: 1.5...3, footBaseline: 907.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .right,
                sourceName: "lie_10.png", displayName: "正面泪形白眼趴卧", primaryCategory: .emotion,
                posture: .lying, locomotionType: .none, movementDirection: .none,
                emotion: .sad, interactionRole: .specialReaction
            ),
            PetPose(
                id: "emotion_bored_head_01", imageName: "XiaoheiEmotionBoredHead01", category: .misc,
                weight: 1, durationRange: 1.5...3, footBaseline: 907.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .right,
                sourceName: "misc_01.png", displayName: "正面被捆住", primaryCategory: .special,
                posture: .restrained, locomotionType: .none, movementDirection: .none,
                emotion: .unknown, interactionRole: .none, isFullBody: false
            ),
            PetPose(
                id: "crouch_annoyed_01", imageName: "XiaoheiCrouchAnnoyed01", category: .special,
                weight: 1, durationRange: 1.5...3, footBaseline: 908.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .left,
                sourceName: "misc_02.png", displayName: "左斜侧半睁眼蜷身弯尾", primaryCategory: .emotion,
                posture: .crouching, locomotionType: .none, movementDirection: .none,
                emotion: .annoyed, interactionRole: .none
            ),
            PetPose(
                id: "run_left_airborne_01", imageName: "XiaoheiRun01", category: .move,
                weight: 0.3, durationRange: 1.5...3, footBaseline: 808.0 / 1024, scale: 1.25,
                preferredProgrammaticEffect: .breathing, nativeFacing: .left,
                sourceName: "run_01.png", displayName: "左右行走姿态（侧面）", primaryCategory: .locomotion,
                posture: .standing, locomotionType: .walk, movementDirection: .left,
                emotion: .neutral, interactionRole: .none, preferredSpeedRange: 24...36
            ),
            PetPose(
                id: "sit_look_left_01", imageName: "XiaoheiSit03", category: .sit,
                weight: 3, durationRange: 4...12, footBaseline: 912.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .left,
                sourceName: "sit_03.png", displayName: "左斜侧端坐直长尾", primaryCategory: .rest,
                posture: .sitting, locomotionType: .none, movementDirection: .none,
                emotion: .neutral, interactionRole: .none
            ),
            PetPose(
                id: "sit_ears_tilted_01", imageName: "XiaoheiSit04", category: .sit,
                weight: 3, durationRange: 4...12, footBaseline: 918.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .left,
                sourceName: "sit_04.png", displayName: "左斜侧大眼垂耳端坐", primaryCategory: .rest,
                posture: .sitting, locomotionType: .none, movementDirection: .none,
                emotion: .neutral, interactionRole: .none
            ),
            PetPose(
                id: "sit_curled_tail_01", imageName: "XiaoheiSit05", category: .sit,
                weight: 1, durationRange: 4...12, footBaseline: 937.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .left,
                sourceName: "sit_05.png", displayName: "左斜侧大眼端坐环尾", primaryCategory: .rest,
                posture: .sitting, locomotionType: .none, movementDirection: .none,
                emotion: .neutral, interactionRole: .none
            ),
            PetPose(
                id: "sleep_curled_01", imageName: "XiaoheiSleep01", category: .sleep,
                weight: 3, durationRange: 10...30, footBaseline: 911.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .slowBreathing, nativeFacing: .left,
                sourceName: "sleep_01.png", displayName: "左斜侧闭眼收爪低卧", primaryCategory: .sleep,
                posture: .lying, locomotionType: .none, movementDirection: .none,
                emotion: .sleepy, interactionRole: .none
            ),
            PetPose(
                id: "sleep_side_curled_01", imageName: "XiaoheiSleepSideCurled01", category: .sleep,
                weight: 1, durationRange: 10...30, footBaseline: 911.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .slowBreathing, nativeFacing: .left,
                sourceName: "sleep_02.png", displayName: "左斜侧闭眼蜷身长尾", primaryCategory: .sleep,
                posture: .lying, locomotionType: .none, movementDirection: .none,
                emotion: .sleepy, interactionRole: .none
            ),
            PetPose(
                id: "sleep_prone_01", imageName: "XiaoheiSleepProne01", category: .sleep,
                weight: 1, durationRange: 10...30, footBaseline: 907.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .slowBreathing, nativeFacing: .left,
                sourceName: "sleep_03.png", displayName: "左斜侧闭眼枕爪趴卧", primaryCategory: .sleep,
                posture: .lying, locomotionType: .none, movementDirection: .none,
                emotion: .sleepy, interactionRole: .none
            ),
            PetPose(
                id: "emotion_shout_front_01", imageName: "XiaoheiEmotionShoutFront01", category: .angry,
                weight: 0.3, durationRange: 1.5...3, footBaseline: 911.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .right,
                sourceName: "special_01.png", displayName: "正面尖牙大张嘴半身", primaryCategory: .emotion,
                posture: .headOnly, locomotionType: .none, movementDirection: .none,
                emotion: .angry, interactionRole: .angryReaction, isFullBody: false
            ),
            PetPose(
                id: "turn_back_bust_01", imageName: "XiaoheiTurnBackBust01", category: .special,
                weight: 0.3, durationRange: 1.5...3, footBaseline: 912.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .right,
                sourceName: "special_03.png", displayName: "背身照（半身）", primaryCategory: .orientation,
                posture: .backFacing, locomotionType: .none, movementDirection: .none,
                emotion: .neutral, interactionRole: .none, isFullBody: false
            ),
            PetPose(
                id: "emotion_annoyed_sweat_01", imageName: "XiaoheiEmotionAnnoyedSweat01", category: .special,
                weight: 0.3, durationRange: 1.5...3, footBaseline: 912.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .left,
                sourceName: "special_04.png", displayName: "半睁眼额头汗滴半身", primaryCategory: .emotion,
                posture: .headOnly, locomotionType: .none, movementDirection: .none,
                emotion: .annoyed, interactionRole: .specialReaction, isFullBody: false
            ),
            PetPose(
                id: "emotion_shout_side_01", imageName: "XiaoheiEmotionShoutSide01", category: .angry,
                weight: 0.3, durationRange: 1.5...3, footBaseline: 912.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .right,
                sourceName: "special_05.png", displayName: "斜前方抬爪尖牙张嘴半身", primaryCategory: .emotion,
                posture: .headOnly, locomotionType: .none, movementDirection: .none,
                emotion: .angry, interactionRole: .angryReaction, isFullBody: false
            ),
            PetPose(
                id: "turn_back_seated_01", imageName: "XiaoheiTurn01", category: .special,
                weight: 0.5, durationRange: 1.5...3, footBaseline: 911.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .right,
                sourceName: "turn_01.png", displayName: "背身照（坐姿）", primaryCategory: .orientation,
                posture: .backFacing, locomotionType: .none, movementDirection: .none,
                emotion: .neutral, interactionRole: .none
            ),
            PetPose(
                id: "walk_down_left_01", imageName: "XiaoheiWalk01", category: .angry,
                weight: 1, durationRange: 2...4, footBaseline: 916.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .tremble, nativeFacing: .left,
                sourceName: "walk_01.png", displayName: "战斗姿态", primaryCategory: .emotion,
                posture: .standing, locomotionType: .none, movementDirection: .none,
                emotion: .angry, interactionRole: .angryReaction
            ),
            PetPose(
                id: "hop_down_left_01", imageName: "XiaoheiWalk02", category: .move,
                weight: 0.5, durationRange: 1.5...3, footBaseline: 924.0 / 1024, scale: 1.05,
                preferredProgrammaticEffect: .breathing, nativeFacing: .left,
                sourceName: "walk_02.png", displayName: "上下行走姿态（斜前视角）", primaryCategory: .locomotion,
                posture: .standing, locomotionType: .walk, movementDirection: .down, movementDirections: [.up, .down],
                emotion: .neutral, interactionRole: .none, preferredSpeedRange: 24...36
            ),
            PetPose(
                id: "interaction_paw_raise_01", imageName: "XiaoheiInteractionPawRaise01", category: .interaction,
                weight: 1, durationRange: 0.5...1.2, footBaseline: 921.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .left,
                sourceName: "interaction_02.png", displayName: "左斜侧抬爪张嘴坐姿", primaryCategory: .interaction,
                posture: .sitting, locomotionType: .none, movementDirection: .none,
                emotion: .playful, interactionRole: .clickReaction
            ),
            PetPose(
                id: "interaction_stretch_on_mat_01", imageName: "XiaoheiInteractionStretchOnMat01", category: .interaction,
                weight: 1, durationRange: 0.5...1.2, footBaseline: 912.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .right,
                sourceName: "interaction_03.png", displayName: "垫子上拱背张嘴伸展", primaryCategory: .interaction,
                posture: .crouching, locomotionType: .none, movementDirection: .none,
                emotion: .angry, interactionRole: .angryReaction
            ),
            PetPose(
                id: "jump_forward_spread_01", imageName: "XiaoheiJumpForwardSpread01", category: .special,
                weight: 1, durationRange: 1.5...3, footBaseline: 1024.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .none, nativeFacing: .right,
                sourceName: "jump_02.png", displayName: "正面大眼展肢低伏", primaryCategory: .airborne,
                posture: .airborne, locomotionType: .jump, movementDirection: .any,
                emotion: .neutral, interactionRole: .dragReaction
            ),
            PetPose(
                id: "airborne_crying_01", imageName: "XiaoheiAirborneCrying01", category: .move,
                weight: 1, durationRange: 1.5...3, footBaseline: 769.0 / 1024, scale: 1.3,
                preferredProgrammaticEffect: .breathing, nativeFacing: .right,
                sourceName: "jump_03.png", displayName: "惨兮兮地跑开", primaryCategory: .locomotion,
                posture: .standing, locomotionType: .run, movementDirection: .any,
                emotion: .sad, interactionRole: .none
            ),
            PetPose(
                id: "lie_awake_bored_01", imageName: "XiaoheiLieAwakeBored01", category: .lie,
                weight: 1, durationRange: 5...15, footBaseline: 909.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .right,
                sourceName: "lie_03.png", displayName: "右斜侧横眼低趴", primaryCategory: .emotion,
                posture: .lying, locomotionType: .none, movementDirection: .none,
                emotion: .bored, interactionRole: .none
            ),
            PetPose(
                id: "interaction_flattened_01", imageName: "XiaoheiInteractionFlattened01", category: .misc,
                weight: 1, durationRange: 0.5...1.2, footBaseline: 909.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .right,
                sourceName: "lie_05.png", displayName: "斜侧被捆住", primaryCategory: .special,
                posture: .restrained, locomotionType: .none, movementDirection: .none,
                emotion: .unknown, interactionRole: .none
            ),
            PetPose(
                id: "lie_drowsy_on_mat_01", imageName: "XiaoheiLieDrowsyOnMat01", category: .lie,
                weight: 1, durationRange: 5...15, footBaseline: 908.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .left,
                sourceName: "lie_09.png", displayName: "垫子上半睁眼低卧", primaryCategory: .rest,
                posture: .lying, locomotionType: .none, movementDirection: .none,
                emotion: .sleepy, interactionRole: .none
            ),
            PetPose(
                id: "sit_look_up_front_01", imageName: "XiaoheiSitLookUpFront01", category: .sit,
                weight: 1, durationRange: 4...12, footBaseline: 920.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .right,
                sourceName: "sit_01.png", displayName: "正面仰头双脚展开坐姿", primaryCategory: .rest,
                posture: .sitting, locomotionType: .none, movementDirection: .none,
                emotion: .neutral, interactionRole: .none
            ),
            PetPose(
                id: "sit_paws_together_01", imageName: "XiaoheiSitPawsTogether01", category: .sit,
                weight: 1, durationRange: 4...12, footBaseline: 921.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .left,
                sourceName: "sit_02.png", displayName: "正面偏斜侧展开后脚坐姿", primaryCategory: .rest,
                posture: .sitting, locomotionType: .none, movementDirection: .none,
                emotion: .neutral, interactionRole: .none
            ),
            PetPose(
                id: "idle_look_up_01", imageName: "XiaoheiIdleLookUp01", category: .idle,
                weight: 1, durationRange: 6...15, footBaseline: 947.0 / 1024, scale: 0.93,
                preferredProgrammaticEffect: .breathing, nativeFacing: .right,
                sourceName: "sit_06.png", displayName: "正面仰头大眼卷尾坐姿", primaryCategory: .neutral,
                posture: .sitting, locomotionType: .none, movementDirection: .none,
                emotion: .neutral, interactionRole: .none
            ),
            PetPose(
                id: "sit_head_tilt_on_mat_01", imageName: "XiaoheiSitHeadTiltOnMat01", category: .sit,
                weight: 1, durationRange: 4...12, footBaseline: 908.0 / 1024, scale: 0.96,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .right,
                sourceName: "sit_07.png", displayName: "黄色垫子上歪头端坐", primaryCategory: .rest,
                posture: .sitting, locomotionType: .none, movementDirection: .none,
                emotion: .neutral, interactionRole: .none
            ),
            PetPose(
                id: "sleep_on_mat_01", imageName: "XiaoheiSleepOnMat01", category: .sleep,
                weight: 1, durationRange: 10...30, footBaseline: 909.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .slowBreathing, nativeFacing: .left,
                sourceName: "sleep_04.png", displayName: "黄色垫子上闭眼趴卧", primaryCategory: .sleep,
                posture: .lying, locomotionType: .none, movementDirection: .none,
                emotion: .sleepy, interactionRole: .none
            ),
            PetPose(
                id: "look_up_bust_01", imageName: "XiaoheiLookUpBust01", category: .special,
                weight: 0.3, durationRange: 1.5...3, footBaseline: 912.0 / 1024, scale: 1,
                preferredProgrammaticEffect: .subtleBreathing, nativeFacing: .right,
                sourceName: "special_02.png", displayName: "仰头大眼垂耳半身", primaryCategory: .neutral,
                posture: .headOnly, locomotionType: .none, movementDirection: .none,
                emotion: .neutral, interactionRole: .none, isFullBody: false
            )
        ],
        behaviorOptions: [
            .init(behavior: .idle, weight: 45), .init(behavior: .turn, weight: 10),
            .init(behavior: .walk, weight: 20), .init(behavior: .sit, weight: 20),
            .init(behavior: .lie, weight: 7), .init(behavior: .sleep, weight: 3),
            .init(behavior: .special, weight: 5)
        ],
        behaviorSequences: PetBehaviorSequence.defaults.map { definition in
            var sequence = definition
            // Crying travel is contextual; keep Run available for manual preview.
            if sequence.id == .run { sequence.weight = 0 }
            return sequence
        },
        throwRecoveryPoseIDs: ["lie_back_stretched_01", "fallen_belly_up_01",
                               "lie_back_paws_forward_01", "lie_back_side_01"],
        wallClimbPoseID: "jump_forward_spread_01"
    )
}
