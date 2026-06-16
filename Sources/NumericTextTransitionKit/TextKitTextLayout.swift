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
    private var font: PlatformFont = .numericTextTransitionDefault
    private var color: PlatformColor = .numericTextTransitionDefaultText
    private var containerSize = CGSize.zero

    init() {
        textContainer.lineFragmentPadding = 0
        textContainer.maximumNumberOfLines = 1
        textContainer.lineBreakMode = .byClipping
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
        self.font = font
        self.color = color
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

    func draw(in context: CGContext, bounds: CGRect, drawingOffset: CGPoint = .zero) {
        updateContainerSize(bounds.size)

        let documentRange = textContentStorage.documentRange
        textLayoutManager.ensureLayout(for: documentRange)
        textLayoutManager.enumerateTextLayoutFragments(
            from: documentRange.location,
            options: []
        ) { layoutFragment in
            let origin = CGPoint(
                x: layoutFragment.layoutFragmentFrame.origin.x + drawingOffset.x,
                y: layoutFragment.layoutFragmentFrame.origin.y + drawingOffset.y
            )
            layoutFragment.draw(at: origin, in: context)
            return true
        }
    }

    func snapshots(
        for changes: [NumericTextChange],
        viewBounds: CGRect,
        drawingOffset: CGPoint = .zero
    ) -> [NumericTextSnapshot] {
        updateContainerSize(viewBounds.size)
        textLayoutManager.ensureLayout(for: textContentStorage.documentRange)

        return changes.flatMap { change in
            frames(for: change.range).map { frame in
                let overlayFrame = frame
                    .offsetBy(dx: drawingOffset.x, dy: drawingOffset.y)
                    .numericTextTransitionExpanded()
                let snapshotLayout = Self()
                snapshotLayout.setText(
                    text,
                    hiddenRanges: Self.hiddenRanges(in: text, except: change.range),
                    font: font,
                    color: color
                )
                return NumericTextSnapshot(
                    textLayout: snapshotLayout,
                    containerBounds: CGRect(origin: .zero, size: viewBounds.size),
                    frame: overlayFrame,
                    drawingOffset: CGPoint(
                        x: drawingOffset.x - overlayFrame.minX,
                        y: drawingOffset.y - overlayFrame.minY
                    ),
                    kind: change.kind
                )
            }
        }
    }

    func fittingSize(
        proposedWidth _: CGFloat,
        font: PlatformFont = .numericTextTransitionDefault,
        color: PlatformColor = .numericTextTransitionDefaultText
    ) -> CGSize {
        let attributedString = Self.attributedString(
            text: text,
            hiddenRanges: hiddenRanges,
            font: font,
            color: color
        )
        let size = attributedString.boundingRect(
            with: CGSize(width: 10_000, height: CGFloat.greatestFiniteMagnitude),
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
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineBreakMode = .byClipping

        let attributedString = NSMutableAttributedString(
            string: text,
            attributes: [
                .font: font,
                .foregroundColor: color,
                .paragraphStyle: paragraphStyle
            ]
        )

        for range in hiddenRanges where NSMaxRange(range) <= attributedString.length {
            attributedString.addAttribute(.foregroundColor, value: PlatformColor.clear, range: range)
        }

        return attributedString
    }

    private static func hiddenRanges(in text: String, except visibleRange: NSRange) -> [NSRange] {
        let textLength = (text as NSString).length
        guard visibleRange.location != NSNotFound,
              visibleRange.location >= 0,
              visibleRange.length > 0,
              NSMaxRange(visibleRange) <= textLength
        else {
            return [NSRange(location: 0, length: textLength)]
        }

        var hiddenRanges: [NSRange] = []
        if visibleRange.location > 0 {
            hiddenRanges.append(NSRange(location: 0, length: visibleRange.location))
        }

        let visibleUpperBound = NSMaxRange(visibleRange)
        if visibleUpperBound < textLength {
            hiddenRanges.append(NSRange(location: visibleUpperBound, length: textLength - visibleUpperBound))
        }

        return hiddenRanges
    }
}

struct NumericTextSnapshot {
    let textLayout: TextKitTextLayout
    let containerBounds: CGRect
    let frame: CGRect
    let drawingOffset: CGPoint
    let kind: NumericTextChange.Kind
}
#endif
