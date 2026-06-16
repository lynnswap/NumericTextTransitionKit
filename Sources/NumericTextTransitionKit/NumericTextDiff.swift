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
        let oldRuns = NumericTextRun.runs(in: oldText)
        let newRuns = NumericTextRun.runs(in: newText)

        if oldRuns.count == newRuns.count, !oldRuns.isEmpty {
            return positionalChanges(oldRuns: oldRuns, newRuns: newRuns)
        }

        return newText
            .difference(from: oldText)
            .compactMap { change -> NumericTextChange? in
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

    private static func positionalChanges(
        oldRuns: [NumericTextRun],
        newRuns: [NumericTextRun]
    ) -> [NumericTextChange] {
        zip(oldRuns, newRuns)
            .flatMap { oldRun, newRun in
                let maximumCount = max(oldRun.characters.count, newRun.characters.count)

                return (0..<maximumCount).flatMap { index -> [NumericTextChange] in
                    let oldCharacter = oldRun.characters[safe: index]
                    let newCharacter = newRun.characters[safe: index]

                    guard oldCharacter?.character != newCharacter?.character else {
                        return []
                    }

                    return [
                        oldCharacter.map {
                            NumericTextChange(
                                kind: .removal,
                                characterOffset: $0.characterOffset,
                                range: $0.range,
                                character: $0.character
                            )
                        },
                        newCharacter.map {
                            NumericTextChange(
                                kind: .insertion,
                                characterOffset: $0.characterOffset,
                                range: $0.range,
                                character: $0.character
                            )
                        }
                    ].compactMap(\.self)
                }
            }
            .sorted { lhs, rhs in
                if lhs.range.location == rhs.range.location {
                    return lhs.kind.sortOrder < rhs.kind.sortOrder
                }

                return lhs.range.location < rhs.range.location
            }
    }

    fileprivate static func nsRangeForCharacter(at offset: Int, in text: String) -> NSRange? {
        guard offset >= 0, offset < text.count else {
            return nil
        }

        let startIndex = text.index(text.startIndex, offsetBy: offset)
        let endIndex = text.index(after: startIndex)
        return NSRange(startIndex..<endIndex, in: text)
    }
}

private struct NumericTextRun {
    let characters: [IndexedNumericCharacter]

    static func runs(in text: String) -> [NumericTextRun] {
        var runs: [NumericTextRun] = []
        var currentCharacters: [IndexedNumericCharacter] = []

        for (offset, character) in text.enumerated() {
            if character.isWholeNumber,
               let range = NumericTextDiff.nsRangeForCharacter(at: offset, in: text) {
                currentCharacters.append(
                    IndexedNumericCharacter(
                        characterOffset: offset,
                        range: range,
                        character: character
                    )
                )
            } else if !currentCharacters.isEmpty {
                runs.append(NumericTextRun(characters: currentCharacters))
                currentCharacters.removeAll(keepingCapacity: true)
            }
        }

        if !currentCharacters.isEmpty {
            runs.append(NumericTextRun(characters: currentCharacters))
        }

        return runs
    }
}

private struct IndexedNumericCharacter {
    let characterOffset: Int
    let range: NSRange
    let character: Character
}

private extension Array {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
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
