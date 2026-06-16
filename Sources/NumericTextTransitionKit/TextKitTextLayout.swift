#if canImport(UIKit) || canImport(AppKit)
import Foundation

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

@MainActor
final class TextKitTextLayout {
    private let textContentStorage = NSTextContentStorage()
    private let textLayoutManager = NSTextLayoutManager()
    private let textContainer = NSTextContainer(size: .zero)

    private var text = ""
    private var hiddenRanges: [NSRange] = []
    private var containerSize = CGSize.zero

    init() {
        textContainer.lineFragmentPadding = 0
        textContentStorage.addTextLayoutManager(textLayoutManager)
        textLayoutManager.textContainer = textContainer
    }

    func setText(
        _ text: String,
        hiddenRanges: [NSRange] = [],
        font: PlatformFont = .numericTextTransitionDefault,
        color: PlatformColor = .numericTextTransitionDefaultText
    ) {
        self.text = text
        self.hiddenRanges = hiddenRanges
        textContentStorage.performEditingTransaction {
            textContentStorage.attributedString = Self.attributedString(
                text: text,
                hiddenRanges: hiddenRanges,
                font: font,
                color: color
            )
        }
    }

    func updateContainerSize(_ size: CGSize) {
        let normalizedSize = CGSize(
            width: max(size.width, 1),
            height: max(size.height, 1)
        )

        guard normalizedSize != containerSize else {
            return
        }

        containerSize = normalizedSize
        textContainer.size = normalizedSize
        textLayoutManager.invalidateLayout(for: textContentStorage.documentRange)
    }

    func draw(in context: CGContext, bounds: CGRect) {
        updateContainerSize(bounds.size)

        let documentRange = textContentStorage.documentRange
        textLayoutManager.ensureLayout(for: documentRange)
        textLayoutManager.enumerateTextLayoutFragments(
            from: documentRange.location,
            options: []
        ) { layoutFragment in
            layoutFragment.draw(at: layoutFragment.layoutFragmentFrame.origin, in: context)
            return true
        }
    }

    func snapshots(for changes: [NumericTextChange], viewBounds: CGRect) -> [NumericTextSnapshot] {
        updateContainerSize(viewBounds.size)
        textLayoutManager.ensureLayout(for: textContentStorage.documentRange)

        return changes.flatMap { change in
            frames(for: change.range).map { frame in
                let overlayFrame = frame.numericTextTransitionExpanded()
                return NumericTextSnapshot(
                    character: String(change.character),
                    frame: overlayFrame,
                    drawOffset: CGPoint(
                        x: frame.minX - overlayFrame.minX,
                        y: frame.minY - overlayFrame.minY
                    ),
                    kind: change.kind
                )
            }
        }
    }

    func fittingSize(
        proposedWidth: CGFloat,
        font: PlatformFont = .numericTextTransitionDefault,
        color: PlatformColor = .numericTextTransitionDefaultText
    ) -> CGSize {
        let measuringWidth = proposedWidth > 0 ? proposedWidth : 10_000
        let attributedString = Self.attributedString(
            text: text,
            hiddenRanges: hiddenRanges,
            font: font,
            color: color
        )
        let size = attributedString.boundingRect(
            with: CGSize(width: measuringWidth, height: CGFloat.greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        ).integral.size

        return CGSize(width: max(size.width, 1), height: max(size.height, 1))
    }

    private func frames(for range: NSRange) -> [CGRect] {
        guard range.location != NSNotFound,
              range.length > 0,
              let startLocation = textContentStorage.location(
                textContentStorage.documentRange.location,
                offsetBy: range.location
              ),
              let endLocation = textContentStorage.location(startLocation, offsetBy: range.length),
              let textRange = NSTextRange(location: startLocation, end: endLocation)
        else {
            return []
        }

        textLayoutManager.ensureLayout(for: textRange)

        var frames: [CGRect] = []
        textLayoutManager.enumerateTextSegments(
            in: textRange,
            type: .standard,
            options: []
        ) { _, frame, _, _ in
            let normalizedFrame = frame.numericTextTransitionPixelAligned
            if !frames.contains(normalizedFrame) {
                frames.append(normalizedFrame)
            }
            return true
        }

        return frames
    }

    private static func attributedString(
        text: String,
        hiddenRanges: [NSRange],
        font: PlatformFont,
        color: PlatformColor
    ) -> NSAttributedString {
        let attributedString = NSMutableAttributedString(
            string: text,
            attributes: [
                .font: font,
                .foregroundColor: color
            ]
        )

        for range in hiddenRanges where NSMaxRange(range) <= attributedString.length {
            attributedString.addAttribute(.foregroundColor, value: PlatformColor.clear, range: range)
        }

        return attributedString
    }
}

struct NumericTextSnapshot {
    let character: String
    let frame: CGRect
    let drawOffset: CGPoint
    let kind: NumericTextChange.Kind
}
#endif
