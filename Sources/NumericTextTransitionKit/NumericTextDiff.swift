import Foundation

struct NumericTextChange: Equatable {
    enum Kind: Equatable {
        case insertion
        case removal
    }

    let kind: Kind
    let characterOffset: Int
    let range: NSRange
    let character: Character
}

enum NumericTextDiff {
    static func changes(from oldText: String, to newText: String) -> [NumericTextChange] {
        newText
            .difference(from: oldText)
            .compactMap { change in
                switch change {
                case .insert(let offset, let character, _):
                    guard character.isWholeNumber,
                          let range = nsRangeForCharacter(at: offset, in: newText)
                    else {
                        return nil
                    }

                    return NumericTextChange(
                        kind: .insertion,
                        characterOffset: offset,
                        range: range,
                        character: character
                    )

                case .remove(let offset, let character, _):
                    guard character.isWholeNumber,
                          let range = nsRangeForCharacter(at: offset, in: oldText)
                    else {
                        return nil
                    }

                    return NumericTextChange(
                        kind: .removal,
                        characterOffset: offset,
                        range: range,
                        character: character
                    )
                }
            }
            .sorted { lhs, rhs in
                if lhs.range.location == rhs.range.location {
                    return lhs.kind.sortOrder < rhs.kind.sortOrder
                }

                return lhs.range.location < rhs.range.location
            }
    }

    private static func nsRangeForCharacter(at offset: Int, in text: String) -> NSRange? {
        guard offset >= 0, offset < text.count else {
            return nil
        }

        let startIndex = text.index(text.startIndex, offsetBy: offset)
        let endIndex = text.index(after: startIndex)
        return NSRange(startIndex..<endIndex, in: text)
    }
}

private extension NumericTextChange.Kind {
    var sortOrder: Int {
        switch self {
        case .removal:
            0
        case .insertion:
            1
        }
    }
}
