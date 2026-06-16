import Foundation

public enum NumericTextTransition: Equatable, Sendable {
    case automatic
    case fade(duration: TimeInterval)
    case roll(duration: TimeInterval = 0.2, countsDown: Bool = false)
}

extension NumericTextTransition {
    var resolved: ResolvedNumericTextTransition {
        switch self {
        case .automatic:
            .roll(duration: 0.2, direction: .countsUp)
        case .fade(let duration):
            .fade(duration: duration)
        case .roll(let duration, let countsDown):
            .roll(duration: duration, direction: countsDown ? .countsDown : .countsUp)
        }
    }
}

enum ResolvedNumericTextTransition: Equatable {
    case fade(duration: TimeInterval)
    case roll(duration: TimeInterval, direction: NumericTextRollDirection)

    var duration: TimeInterval {
        switch self {
        case .fade(let duration), .roll(let duration, _):
            duration
        }
    }
}

enum NumericTextRollDirection: Equatable {
    case countsUp
    case countsDown
}
