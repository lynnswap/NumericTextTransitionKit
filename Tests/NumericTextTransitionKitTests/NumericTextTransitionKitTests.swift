import Foundation
import Testing
@testable import NumericTextTransitionKit

@Suite("Numeric text diff")
struct NumericTextTransitionKitTests {
    @Test("resolves automatic as a count-up roll")
    func resolvesAutomaticAsCountUpRoll() {
        #expect(NumericTextTransition.automatic.resolved == .roll(duration: 0.2, direction: .countsUp))
    }

    @Test("defaults roll to count up")
    func defaultsRollToCountUp() {
        #expect(NumericTextTransition.roll().resolved == .roll(duration: 0.2, direction: .countsUp))
    }

    @Test("resolves count down roll")
    func resolvesCountDownRoll() {
        #expect(
            NumericTextTransition.roll(duration: 0.35, countsDown: true).resolved ==
                .roll(duration: 0.35, direction: .countsDown)
        )
    }

    #if canImport(UIKit) || canImport(AppKit)
    @MainActor
    @Test("roll view intrinsic size reserves vertical animation space")
    func rollViewIntrinsicSizeReservesVerticalAnimationSpace() {
        let fadeView = NumericTextTransitionView(text: "for: 12s", transition: .fade(duration: 0.2))
        let rollView = NumericTextTransitionView(text: "for: 12s", transition: .roll())

        let fadeSize = fadeView.intrinsicContentSize
        let rollSize = rollView.intrinsicContentSize

        #expect(rollSize.width == fadeSize.width)
        #expect(rollSize.height >= fadeSize.height * 2.5)
    }

    @MainActor
    @Test("roll view fitting size remains single line when proposed width is narrow")
    func rollViewFittingSizeRemainsSingleLineWhenProposedWidthIsNarrow() {
        let rollView = NumericTextTransitionView(text: "for: 1200s", transition: .roll())

        let intrinsicSize = rollView.intrinsicContentSize
        let narrowSize = rollView.sizeThatFits(CGSize(width: 60, height: 1_000))

        #expect(narrowSize.width == intrinsicSize.width)
        #expect(narrowSize.height == intrinsicSize.height)
    }
    #endif

    @Test("returns no changes when text is unchanged")
    func returnsNoChangesWhenTextIsUnchanged() {
        expectChanges(from: "running for: 10s", to: "running for: 10s", [])
    }

    @Test("ignores text with no numeric characters")
    func ignoresTextWithNoNumericCharacters() {
        expectChanges(from: "queued", to: "running", [])
    }

    @Test("detects a changed digit inside mixed text")
    func detectsChangedDigitInsideMixedText() {
        expectChanges(
            from: "token 10s",
            to: "token 11s",
            [
                change(.removal, offset: 7, location: 7, character: "0"),
                change(.insertion, offset: 7, location: 7, character: "1")
            ]
        )
    }

    @Test("detects multiple digit changes across numeric runs")
    func detectsMultipleDigitChangesAcrossNumericRuns() {
        expectChanges(
            from: "Build #42 finished in 10s",
            to: "Build #43 finished in 11s",
            [
                change(.removal, offset: 8, location: 8, character: "2"),
                change(.insertion, offset: 8, location: 8, character: "3"),
                change(.removal, offset: 23, location: 23, character: "0"),
                change(.insertion, offset: 23, location: 23, character: "1")
            ]
        )
    }

    @Test("ignores nonnumeric edits adjacent to numeric runs")
    func ignoresNonnumericEditsAdjacentToNumericRuns() {
        expectChanges(from: "label 10s", to: "label 10ms", [])
        expectChanges(from: "label 10s", to: "value 10s", [])
    }

    @Test("ignores separator edits that preserve numeric characters")
    func ignoresSeparatorEditsThatPreserveNumericCharacters() {
        expectChanges(from: "v12", to: "v1 2", [])
        expectChanges(from: "v1 2", to: "v12", [])
        expectChanges(from: "1,000", to: "1000", [])
    }

    @Test("detects numeric insertions")
    func detectsNumericInsertions() {
        expectChanges(
            from: "9",
            to: "10",
            [
                change(.removal, offset: 0, location: 0, character: "9"),
                change(.insertion, offset: 0, location: 0, character: "1"),
                change(.insertion, offset: 1, location: 1, character: "0")
            ]
        )

        expectChanges(
            from: "build",
            to: "build 1",
            [
                change(.insertion, offset: 6, location: 6, character: "1")
            ]
        )
    }

    @Test("detects numeric removals")
    func detectsNumericRemovals() {
        expectChanges(
            from: "100",
            to: "99",
            [
                change(.removal, offset: 0, location: 0, character: "1"),
                change(.insertion, offset: 0, location: 0, character: "9"),
                change(.removal, offset: 1, location: 1, character: "0"),
                change(.insertion, offset: 1, location: 1, character: "9"),
                change(.removal, offset: 2, location: 2, character: "0")
            ]
        )

        expectChanges(
            from: "build 1",
            to: "build",
            [
                change(.removal, offset: 6, location: 6, character: "1")
            ]
        )
    }

    @Test("diffs repeated digits by position within numeric runs")
    func diffsRepeatedDigitsByPositionWithinNumericRuns() {
        expectChanges(
            from: "109",
            to: "110",
            [
                change(.removal, offset: 1, location: 1, character: "0"),
                change(.insertion, offset: 1, location: 1, character: "1"),
                change(.removal, offset: 2, location: 2, character: "9"),
                change(.insertion, offset: 2, location: 2, character: "0")
            ]
        )
    }

    @Test("handles sign decimal and grouping separators as nonnumeric characters")
    func handlesSignDecimalAndGroupingSeparatorsAsNonnumericCharacters() {
        expectChanges(
            from: "-1.09",
            to: "-2.10",
            [
                change(.removal, offset: 1, location: 1, character: "1"),
                change(.insertion, offset: 1, location: 1, character: "2"),
                change(.removal, offset: 3, location: 3, character: "0"),
                change(.insertion, offset: 3, location: 3, character: "1"),
                change(.removal, offset: 4, location: 4, character: "9"),
                change(.insertion, offset: 4, location: 4, character: "0")
            ]
        )

        expectChanges(
            from: "1,000",
            to: "2,000",
            [
                change(.removal, offset: 0, location: 0, character: "1"),
                change(.insertion, offset: 0, location: 0, character: "2")
            ]
        )
    }

    @Test("supports Japanese text and fullwidth digits")
    func supportsJapaneseTextAndFullwidthDigits() {
        expectChanges(
            from: "残り10秒",
            to: "残り11秒",
            [
                change(.removal, offset: 3, location: 3, character: "0"),
                change(.insertion, offset: 3, location: 3, character: "1")
            ]
        )

        expectChanges(
            from: "残り１０秒",
            to: "残り１１秒",
            [
                change(.removal, offset: 3, location: 3, character: "０"),
                change(.insertion, offset: 3, location: 3, character: "１")
            ]
        )
    }

    @Test("supports Arabic-Indic and superscript whole number characters")
    func supportsArabicIndicAndSuperscriptWholeNumberCharacters() {
        expectChanges(
            from: "٣ files",
            to: "٤ files",
            [
                change(.removal, offset: 0, location: 0, character: "٣"),
                change(.insertion, offset: 0, location: 0, character: "٤")
            ]
        )

        expectChanges(
            from: "x²",
            to: "x³",
            [
                change(.removal, offset: 1, location: 1, character: "²"),
                change(.insertion, offset: 1, location: 1, character: "³")
            ]
        )
    }

    @Test("uses UTF-16 ranges after non-BMP characters")
    func usesUTF16RangesAfterNonBMPCharacters() {
        expectChanges(
            from: "🚀 9",
            to: "🚀 10",
            [
                change(.removal, offset: 2, location: 3, character: "9"),
                change(.insertion, offset: 2, location: 3, character: "1"),
                change(.insertion, offset: 3, location: 4, character: "0")
            ]
        )
    }
}

private func expectChanges(
    from oldText: String,
    to newText: String,
    _ expectedChanges: [NumericTextChange]
) {
    #expect(NumericTextDiff.changes(from: oldText, to: newText) == expectedChanges)
}

private func change(
    _ kind: NumericTextChange.Kind,
    offset: Int,
    location: Int,
    length: Int = 1,
    character: Character
) -> NumericTextChange {
    NumericTextChange(
        kind: kind,
        characterOffset: offset,
        range: NSRange(location: location, length: length),
        character: character
    )
}
