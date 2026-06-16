import Foundation
import Testing
@testable import NumericTextTransitionKit

@Suite("Numeric text diff")
struct NumericTextTransitionKitTests {
    @Test("detects a changed digit inside mixed text")
    func detectsChangedDigitInsideMixedText() {
        let changes = NumericTextDiff.changes(from: "token 10s", to: "token 11s")

        #expect(changes == [
            NumericTextChange(kind: .removal, characterOffset: 7, range: NSRange(location: 7, length: 1), character: "0"),
            NumericTextChange(kind: .insertion, characterOffset: 7, range: NSRange(location: 7, length: 1), character: "1")
        ])
    }

    @Test("detects multiple digit changes")
    func detectsMultipleDigitChanges() {
        let changes = NumericTextDiff.changes(
            from: "Build #42 finished in 10s",
            to: "Build #43 finished in 11s"
        )

        #expect(changes.count == 4)
        #expect(changes.contains { $0.kind == .removal && $0.character == "2" })
        #expect(changes.contains { $0.kind == .insertion && $0.character == "3" })
        #expect(changes.contains { $0.kind == .removal && $0.character == "0" })
        #expect(changes.contains { $0.kind == .insertion && $0.character == "1" })
    }

    @Test("ignores nonnumeric edits")
    func ignoresNonnumericEdits() {
        let changes = NumericTextDiff.changes(from: "label 10s", to: "label 10ms")

        #expect(changes.isEmpty)
    }

    @Test("detects numeric insertions and removals")
    func detectsNumericInsertionsAndRemovals() {
        let insertionChanges = NumericTextDiff.changes(from: "9", to: "10")
        let removalChanges = NumericTextDiff.changes(from: "100", to: "99")

        #expect(insertionChanges.contains { $0.kind == .insertion && $0.character == "1" })
        #expect(insertionChanges.contains { $0.kind == .insertion && $0.character == "0" })
        #expect(insertionChanges.contains { $0.kind == .removal && $0.character == "9" })

        #expect(removalChanges.contains { $0.kind == .removal && $0.character == "1" })
        #expect(removalChanges.contains { $0.kind == .removal && $0.character == "0" })
        #expect(removalChanges.contains { $0.kind == .insertion && $0.character == "9" })
    }

    @Test("diffs repeated digits by position within numeric runs")
    func diffsRepeatedDigitsByPositionWithinNumericRuns() {
        let changes = NumericTextDiff.changes(from: "109", to: "110")

        #expect(changes == [
            NumericTextChange(kind: .removal, characterOffset: 1, range: NSRange(location: 1, length: 1), character: "0"),
            NumericTextChange(kind: .insertion, characterOffset: 1, range: NSRange(location: 1, length: 1), character: "1"),
            NumericTextChange(kind: .removal, characterOffset: 2, range: NSRange(location: 2, length: 1), character: "9"),
            NumericTextChange(kind: .insertion, characterOffset: 2, range: NSRange(location: 2, length: 1), character: "0")
        ])
    }

    @Test("supports Japanese text and fullwidth digits")
    func supportsJapaneseTextAndFullwidthDigits() {
        let japaneseChanges = NumericTextDiff.changes(from: "残り10秒", to: "残り11秒")
        let fullwidthChanges = NumericTextDiff.changes(from: "残り１０秒", to: "残り１１秒")

        #expect(japaneseChanges.map(\.character) == ["0", "1"])
        #expect(fullwidthChanges.map(\.character) == ["０", "１"])
    }
}
