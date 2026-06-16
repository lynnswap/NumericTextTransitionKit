import Foundation

public enum NumericTextTransition: Equatable, Sendable {
    case automatic
    case fade(duration: TimeInterval)
    case slide(duration: TimeInterval, edge: Edge)

    public enum Edge: Equatable, Sendable {
        case top
        case bottom
        case leading
        case trailing
    }
}

extension NumericTextTransition {
    var resolved: ResolvedNumericTextTransition {
        switch self {
        case .automatic:
            .slide(duration: 0.25, edge: .top)
        case .fade(let duration):
            .fade(duration: duration)
        case .slide(let duration, let edge):
            .slide(duration: duration, edge: edge)
        }
    }
}

enum ResolvedNumericTextTransition: Equatable {
    case fade(duration: TimeInterval)
    case slide(duration: TimeInterval, edge: NumericTextTransition.Edge)

    var duration: TimeInterval {
        switch self {
        case .fade(let duration), .slide(let duration, _):
            duration
        }
    }
}
