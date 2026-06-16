#if canImport(UIKit) || canImport(AppKit)
import Foundation

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

@MainActor
public final class NumericTextTransitionView: NumericTextTransitionPlatformView {
    public var text: String {
        get { currentText }
        set { setText(newValue, animated: hasAppliedInitialText) }
    }

    public var transition: NumericTextTransition

    private let textLayout = TextKitTextLayout()
    private var currentText = ""
    private var hasAppliedInitialText = false
    private var overlayViews: [NumericTextOverlayView] = []
    private var animationGeneration = 0
    private var font: PlatformFont = .numericTextTransitionDefault
    private var textColor: PlatformColor = .numericTextTransitionDefaultText

    public convenience init(
        text: String = "",
        transition: NumericTextTransition = .automatic
    ) {
        self.init(frame: .zero)
        self.transition = transition
        setText(text, animated: false)
    }

    public override init(frame: CGRect) {
        transition = .automatic
        super.init(frame: frame)
        commonInit()
    }

    public required init?(coder: NSCoder) {
        transition = .automatic
        super.init(coder: coder)
        commonInit()
        setText("", animated: false)
    }

    #if canImport(AppKit) && !canImport(UIKit)
    public override var isFlipped: Bool {
        true
    }
    #endif

    private func commonInit() {
        #if canImport(UIKit)
        backgroundColor = .clear
        isOpaque = false
        #elseif canImport(AppKit)
        wantsLayer = true
        #endif
        updateLayoutText(currentText)
    }

    func setRenderingAttributes(font: PlatformFont, textColor: PlatformColor) {
        self.font = font
        self.textColor = textColor
        updateLayoutText(currentText)
        invalidateDisplayAndIntrinsicContentSize()
    }

    private func setText(_ newText: String, animated: Bool) {
        if !hasAppliedInitialText {
            hasAppliedInitialText = true
            currentText = newText
            updateLayoutText(newText)
            invalidateDisplayAndIntrinsicContentSize()
            return
        }

        guard currentText != newText else {
            return
        }

        animationGeneration += 1
        finishActiveAnimation()

        let oldText = currentText
        let oldIntrinsicSize = textLayout.fittingSize(proposedWidth: 0, font: font, color: textColor)
        let changes = NumericTextDiff.changes(from: oldText, to: newText)
        let removals = changes.filter { $0.kind == .removal }
        let insertions = changes.filter { $0.kind == .insertion }
        let outgoingSnapshots = textLayout.snapshots(for: removals, viewBounds: effectiveBounds)

        currentText = newText
        let hiddenRanges = animated ? insertions.map(\.range) : []
        updateLayoutText(newText, hiddenRanges: hiddenRanges)
        invalidateDisplayAndIntrinsicContentSize()

        guard animated else {
            return
        }

        let incomingSnapshotBounds = boundsForIncomingSnapshots(oldIntrinsicSize: oldIntrinsicSize)
        let incomingSnapshots = textLayout.snapshots(for: insertions, viewBounds: incomingSnapshotBounds)
        let snapshots = outgoingSnapshots + incomingSnapshots

        guard !snapshots.isEmpty else {
            updateLayoutText(newText)
            invalidateDisplayAndIntrinsicContentSize()
            return
        }

        animate(snapshots, generation: animationGeneration)
    }

    private func animate(_ snapshots: [NumericTextSnapshot], generation: Int) {
        removeOverlayViews()

        let resolvedTransition = transition.resolved
        let overlays = snapshots.map { snapshot in
            let overlayView = NumericTextOverlayView(
                text: snapshot.character,
                font: font,
                textColor: textColor,
                drawOffset: snapshot.drawOffset
            )
            overlayView.frame = startingFrame(
                for: snapshot,
                originalFrame: snapshot.frame,
                transition: resolvedTransition
            )
            overlayView.alphaForPlatform = snapshot.kind == .insertion ? 0 : 1
            addSubview(overlayView)
            return overlayView
        }
        overlayViews = overlays

        #if canImport(UIKit)
        let animations = {
            for (snapshot, overlayView) in zip(snapshots, overlays) {
                overlayView.alphaForPlatform = snapshot.kind == .insertion ? 1 : 0
                overlayView.frame = self.endingFrame(
                    for: snapshot,
                    originalFrame: overlayView.frame,
                    targetFrame: snapshot.frame,
                    transition: resolvedTransition
                )
            }
        }

        UIView.animate(
            withDuration: max(resolvedTransition.duration, 0),
            delay: 0,
            options: [.beginFromCurrentState, .curveEaseInOut],
            animations: animations,
            completion: { [weak self] _ in
                self?.finishAnimationIfCurrent(generation: generation)
            }
        )
        #elseif canImport(AppKit)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = max(resolvedTransition.duration, 0)
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)

            for (snapshot, overlayView) in zip(snapshots, overlays) {
                overlayView.animator().alphaValue = snapshot.kind == .insertion ? 1 : 0
                overlayView.animator().frame = self.endingFrame(
                    for: snapshot,
                    originalFrame: overlayView.frame,
                    targetFrame: snapshot.frame,
                    transition: resolvedTransition
                )
            }
        } completionHandler: {
            Task { @MainActor [weak self] in
                self?.finishAnimationIfCurrent(generation: generation)
            }
        }
        #endif
    }

    private func finishAnimationIfCurrent(generation: Int) {
        guard generation == animationGeneration else {
            return
        }

        finishActiveAnimation()
    }

    private func startingFrame(
        for snapshot: NumericTextSnapshot,
        originalFrame: CGRect,
        transition: ResolvedNumericTextTransition
    ) -> CGRect {
        switch transition {
        case .fade:
            return originalFrame
        case .slide(_, let edge):
            guard snapshot.kind == .insertion else {
                return originalFrame
            }

            return offsetFrame(
                originalFrame,
                edge: edge,
                multiplier: -1
            )
        }
    }

    private func endingFrame(
        for snapshot: NumericTextSnapshot,
        originalFrame: CGRect,
        targetFrame: CGRect,
        transition: ResolvedNumericTextTransition
    ) -> CGRect {
        switch transition {
        case .fade:
            return targetFrame
        case .slide(_, let edge):
            guard snapshot.kind == .removal else {
                return targetFrame
            }

            return offsetFrame(originalFrame, edge: edge, multiplier: 1)
        }
    }

    private func offsetFrame(
        _ frame: CGRect,
        edge: NumericTextTransition.Edge,
        multiplier: CGFloat
    ) -> CGRect {
        let distance: CGFloat = switch edge {
        case .top, .bottom:
            max(frame.height, 1)
        case .leading, .trailing:
            max(frame.width, 1)
        }

        var offsetFrame = frame

        switch edge {
        case .top:
            offsetFrame.origin.y -= distance * multiplier
        case .bottom:
            offsetFrame.origin.y += distance * multiplier
        case .leading:
            offsetFrame.origin.x -= distance * multiplier
        case .trailing:
            offsetFrame.origin.x += distance * multiplier
        }

        return offsetFrame
    }

    private func finishActiveAnimation() {
        removeOverlayViews()
        updateLayoutText(currentText)
        invalidateDisplayAndIntrinsicContentSize()
    }

    private func updateLayoutText(_ text: String, hiddenRanges: [NSRange] = []) {
        textLayout.setText(
            text,
            hiddenRanges: hiddenRanges,
            font: font,
            color: textColor
        )
    }

    private func removeOverlayViews() {
        for overlayView in overlayViews {
            overlayView.removeFromSuperview()
        }
        overlayViews.removeAll()
    }

    private var effectiveBounds: CGRect {
        if bounds.width > 0, bounds.height > 0 {
            return bounds
        }

        return CGRect(origin: .zero, size: CGSize(width: 10_000, height: 10_000))
    }

    private func boundsForIncomingSnapshots(oldIntrinsicSize: CGSize) -> CGRect {
        let currentBounds = effectiveBounds
        guard bounds.width > 0, bounds.height > 0 else {
            return currentBounds
        }

        let pixelTolerance: CGFloat = 1
        let isIntrinsicSized =
            abs(currentBounds.width - oldIntrinsicSize.width) <= pixelTolerance &&
            abs(currentBounds.height - oldIntrinsicSize.height) <= pixelTolerance

        guard isIntrinsicSized else {
            return currentBounds
        }

        let newIntrinsicSize = textLayout.fittingSize(proposedWidth: 0, font: font, color: textColor)
        return CGRect(
            origin: currentBounds.origin,
            size: CGSize(
                width: max(currentBounds.width, newIntrinsicSize.width),
                height: max(currentBounds.height, newIntrinsicSize.height)
            )
        )
    }

    private func invalidateDisplayAndIntrinsicContentSize() {
        invalidateIntrinsicContentSize()
        #if canImport(UIKit)
        setNeedsDisplay()
        #elseif canImport(AppKit)
        needsDisplay = true
        #endif
    }

    #if canImport(UIKit)
    public override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else {
            return
        }

        textLayout.draw(in: context, bounds: bounds)
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        textLayout.updateContainerSize(bounds.size)
        setNeedsDisplay()
    }

    public override var intrinsicContentSize: CGSize {
        textLayout.fittingSize(proposedWidth: 0, font: font, color: textColor)
    }

    public override func sizeThatFits(_ size: CGSize) -> CGSize {
        textLayout.fittingSize(proposedWidth: size.width, font: font, color: textColor)
    }
    #elseif canImport(AppKit)
    public override func draw(_ dirtyRect: CGRect) {
        guard let context = NSGraphicsContext.current?.cgContext else {
            return
        }

        textLayout.draw(in: context, bounds: bounds)
    }

    public override func layout() {
        super.layout()
        textLayout.updateContainerSize(bounds.size)
        needsDisplay = true
    }

    public override var intrinsicContentSize: NSSize {
        textLayout.fittingSize(proposedWidth: 0, font: font, color: textColor)
    }

    public func sizeThatFits(_ size: CGSize) -> CGSize {
        textLayout.fittingSize(proposedWidth: size.width, font: font, color: textColor)
    }
    #endif
}

@MainActor
private final class NumericTextOverlayView: PlatformView {
    private let text: String
    private let font: PlatformFont
    private let textColor: PlatformColor
    private let drawOffset: CGPoint

    init(text: String, font: PlatformFont, textColor: PlatformColor, drawOffset: CGPoint) {
        self.text = text
        self.font = font
        self.textColor = textColor
        self.drawOffset = drawOffset
        super.init(frame: .zero)
        #if canImport(UIKit)
        backgroundColor = .clear
        isOpaque = false
        #elseif canImport(AppKit)
        wantsLayer = true
        #endif
    }

    required init?(coder: NSCoder) {
        nil
    }

    var alphaForPlatform: CGFloat {
        get {
            #if canImport(UIKit)
            alpha
            #elseif canImport(AppKit)
            alphaValue
            #endif
        }
        set {
            #if canImport(UIKit)
            alpha = newValue
            #elseif canImport(AppKit)
            alphaValue = newValue
            #endif
        }
    }

    #if canImport(AppKit) && !canImport(UIKit)
    override var isFlipped: Bool {
        true
    }
    #endif

    #if canImport(UIKit)
    override func draw(_ rect: CGRect) {
        drawText()
    }
    #elseif canImport(AppKit)
    override func draw(_ dirtyRect: CGRect) {
        drawText()
    }
    #endif

    private func drawText() {
        NSAttributedString(
            string: text,
            attributes: [
                .font: font,
                .foregroundColor: textColor
            ]
        )
        .draw(at: drawOffset)
    }
}

#if DEBUG
import SwiftUI
@MainActor
private final class NumericTextTransitionCountingPreviewView: PlatformView {
    private let textView = NumericTextTransitionView(
        text: "for: 0s",
        transition: .slide(duration: 0.2, edge: .top)
    )
    private var timer: Timer?
    private var count = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        nil
    }

    isolated deinit {
        timer?.invalidate()
    }

    private func commonInit() {
        #if canImport(UIKit)
        backgroundColor = .clear
        textView.setRenderingAttributes(
            font: .monospacedSystemFont(ofSize: 32, weight: .semibold),
            textColor: .label
        )
        #elseif canImport(AppKit)
        wantsLayer = true
        textView.setRenderingAttributes(
            font: .monospacedSystemFont(ofSize: 32, weight: .semibold),
            textColor: .labelColor
        )
        #endif

        addSubview(textView)
        startCounting()
    }

    private func startCounting() {
        timer?.invalidate()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.advanceCount()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func advanceCount() {
        count += 1
        textView.text = "for: \(count)s"
    }

    #if canImport(UIKit)
    override var intrinsicContentSize: CGSize {
        CGSize(width: 180, height: 48)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        textView.frame = bounds
    }
    #elseif canImport(AppKit)
    override var isFlipped: Bool {
        true
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 180, height: 48)
    }

    override func layout() {
        super.layout()
        textView.frame = bounds
    }
    #endif
}

#Preview("Counting Up") {
    NumericTextTransitionCountingPreviewView(frame: CGRect(x: 0, y: 0, width: 180, height: 48))
}
#endif
#endif
