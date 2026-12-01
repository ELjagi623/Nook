import Foundation

struct PetCharacter {
    let assetName: String
    var footBaseline: Double = 1
    var nativeFacing: PetFacing = .right
    var animations: [PetAnimation] = [
        PetAnimation(name: "idle", kind: .idle),
        PetAnimation(name: "walk", kind: .walk),
        PetAnimation(name: "interaction", kind: .interaction, loop: false)
    ]
    var id: String = "default"
    var displayName: String = "Pet"
    var defaultPose: String? = nil
    var poses: [PetPose] = []
    var behaviorOptions: [PetBehaviorOption] = PetBehaviorOption.defaults
    var behaviorSequences: [PetBehaviorSequence] = PetBehaviorSequence.defaults
    var throwRecoveryPoseIDs: [String] = []
    // Explicit provisional still, not a ground-walk pose reclassified as climbing.
    var wallClimbPoseID: String? = nil
    // Future local character packs can resolve relative frame paths here.
    var resourceDirectory: URL? = nil
}
