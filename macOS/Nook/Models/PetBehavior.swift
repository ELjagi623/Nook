import Foundation

enum PetBehavior: CaseIterable {
    case idle
    case turn
    case walk
    case sit, lie, sleep, special

    var weight: Double {
        switch self {
        case .idle: 65
        case .turn: 15
        case .walk: 20
        case .sit: 15
        case .lie: 7
        case .sleep: 3
        case .special: 5
        }
    }

    static func choose(unitRandom: Double = Double.random(in: 0..<1)) -> PetBehavior {
        let choices: [PetBehavior] = [.idle, .turn, .walk]
        let index = WeightedSelection.index(weights: choices.map(\.weight), unitRandom: unitRandom) ?? 0
        return choices[index]
    }
}

struct PetBehaviorOption {
    let behavior: PetBehavior
    let weight: Double

    static let defaults: [PetBehaviorOption] = [
        .init(behavior: .idle, weight: 40), .init(behavior: .turn, weight: 10),
        .init(behavior: .walk, weight: 20), .init(behavior: .sit, weight: 15),
        .init(behavior: .lie, weight: 7), .init(behavior: .sleep, weight: 3),
        .init(behavior: .special, weight: 5)
    ]
}
