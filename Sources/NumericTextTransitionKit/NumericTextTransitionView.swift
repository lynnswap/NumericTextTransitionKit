#if canImport(UIKit) || canImport(AppKit)
import Foundation
import QuartzCore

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

    public var transition: NumericTextTransition {
        didSet {
            invalidateDisplayAndIntrinsicContentSize()
        }
    }

    private let textLayout = TextKitTextLayout()
    private var currentText = ""
    private var hasAppliedInitialText = false
    private var overlayViews: [NumericTextOverlayView] = []
    private var animationGeneration = 0
    private var font: PlatformFont = .numericTextTransitionDefault
    private var textColor: PlatformColor = .numericTextTransitionDefaultText
    private var explicitDrawingOffset: CGPoint?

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

    func setDrawingOffset(_ drawingOffset: CGPoint) {
        guard explicitDrawingOffset != drawingOffset else {
            return
        }

        explicitDrawingOffset = drawingOffset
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
        let oldIntrinsicSize = fittingSize(proposedWidth: 0)
        let changes = NumericTextDiff.changes(from: oldText, to: newText)
        let removals = changes.filter { $0.kind == .removal }
        let insertions = changes.filter { $0.kind == .insertion }
        let outgoingDrawingOffset = effectiveDrawingOffset
        let outgoingSnapshots = textLayout.snapshots(
            for: removals,
            viewBounds: effectiveBounds,
            drawingOffset: outgoingDrawingOffset
        )

        currentText = newText
        let hiddenRanges = animated ? insertions.map(\.range) : []
        updateLayoutText(newText, hiddenRanges: hiddenRanges)
        invalidateDisplayAndIntrinsicContentSize()

        guard animated else {
            return
        }

        let incomingSnapshotBounds = boundsForIncomingSnapshots(oldIntrinsicSize: oldIntrinsicSize)
        let incomingDrawingOffset = effectiveDrawingOffset
        let incomingSnapshots = textLayout.snapshots(
            for: insertions,
            viewBounds: incomingSnapshotBounds,
            drawingOffset: incomingDrawingOffset
        )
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
            let overlayView = NumericTextOverlayView(snapshot: snapshot)
            overlayView.frame = startingFrame(
                for: snapshot,
                originalFrame: snapshot.frame,
                transition: resolvedTransition
            )
            overlayView.opacityForAnimation = snapshot.kind == .insertion ? 0 : 1
            addSubview(overlayView)
            return overlayView
        }
        overlayViews = overlays

        animateWithCoreAnimation(
            snapshots: snapshots,
            overlays: overlays,
            transition: resolvedTransition,
            generation: generation
        )
    }

    private func animateWithCoreAnimation(
        snapshots: [NumericTextSnapshot],
        overlays: [NumericTextOverlayView],
        transition: ResolvedNumericTextTransition,
        generation: Int
    ) {
        let duration = max(transition.duration, 0)
        let timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)

        guard duration > 0 else {
            for (snapshot, overlayView) in zip(snapshots, overlays) {
                overlayView.frame = endingFrame(
                    for: snapshot,
                    originalFrame: overlayView.frame,
                    targetFrame: snapshot.frame,
                    transition: transition
                )
                overlayView.opacityForAnimation = snapshot.kind == .insertion ? 1 : 0
            }
            finishAnimationIfCurrent(generation: generation)
            return
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock {
            Task { @MainActor [weak self] in
                self?.finishAnimationIfCurrent(generation: generation)
            }
        }

        for (snapshot, overlayView) in zip(snapshots, overlays) {
            let layer = overlayView.animationLayer
            let startingPosition = layer.position
            let startingOpacity = layer.opacity

            overlayView.frame = endingFrame(
                for: snapshot,
                originalFrame: overlayView.frame,
                targetFrame: snapshot.frame,
                transition: transition
            )
            overlayView.opacityForAnimation = snapshot.kind == .insertion ? 1 : 0

            let positionAnimation = CABasicAnimation(keyPath: "position")
            positionAnimation.fromValue = NSValue.numericTextTransitionValue(point: startingPosition)
            positionAnimation.toValue = NSValue.numericTextTransitionValue(point: layer.position)
            positionAnimation.duration = duration
            positionAnimation.timingFunction = timingFunction

            let opacityAnimation = CABasicAnimation(keyPath: "opacity")
            opacityAnimation.fromValue = NSNumber(value: startingOpacity)
            opacityAnimation.toValue = NSNumber(value: layer.opacity)
            opacityAnimation.duration = duration
            opacityAnimation.timingFunction = timingFunction

            layer.add(positionAnimation, forKey: "NumericTextTransition.position")
            layer.add(opacityAnimation, forKey: "NumericTextTransition.opacity")
        }

        CATransaction.commit()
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
        case .roll(_, let direction):
            guard snapshot.kind == .insertion else {
                return originalFrame
            }

            return offsetFrame(
                originalFrame,
                direction: direction,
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
        case .roll(_, let direction):
            guard snapshot.kind == .removal else {
                return targetFrame
            }

            return offsetFrame(originalFrame, direction: direction, multiplier: 1)
        }
    }

    private func offsetFrame(
        _ frame: CGRect,
        direction: NumericTextRollDirection,
        multiplier: CGFloat
    ) -> CGRect {
        let distance = max(frame.height, 1)

        var offsetFrame = frame

        switch direction {
        case .countsUp:
            offsetFrame.origin.y -= distance * multiplier
        case .countsDown:
            offsetFrame.origin.y += distance * multiplier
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

        let newIntrinsicSize = fittingSize(proposedWidth: 0)
        return CGRect(
            origin: currentBounds.origin,
            size: CGSize(
                width: max(currentBounds.width, newIntrinsicSize.width),
                height: max(currentBounds.height, newIntrinsicSize.height)
            )
        )
    }

    private var effectiveDrawingOffset: CGPoint {
        if let explicitDrawingOffset {
            return explicitDrawingOffset
        }

        return CGPoint(
            x: 0,
            y: verticalAnimationPadding(for: measuredTextSize(proposedWidth: currentLayoutWidth))
        )
    }

    private var currentLayoutWidth: CGFloat {
        bounds.width > 0 ? bounds.width : 0
    }

    private func fittingSize(proposedWidth: CGFloat) -> CGSize {
        sizeIncludingAnimationPadding(measuredTextSize(proposedWidth: proposedWidth))
    }

    private func measuredTextSize(proposedWidth: CGFloat) -> CGSize {
        textLayout.fittingSize(proposedWidth: proposedWidth, font: font, color: textColor)
    }

    private func sizeIncludingAnimationPadding(_ textSize: CGSize) -> CGSize {
        let verticalAnimationPadding = verticalAnimationPadding(for: textSize)
        return CGSize(
            width: textSize.width,
            height: textSize.height + verticalAnimationPadding * 2
        )
    }

    private func verticalAnimationPadding(for textSize: CGSize) -> CGFloat {
        if let explicitDrawingOffset {
            return max(explicitDrawingOffset.y, 0)
        }

        switch transition.resolved {
        case .fade:
            return 0
        case .roll:
            return textSize.height
        }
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

        textLayout.draw(in: context, bounds: bounds, drawingOffset: effectiveDrawingOffset)
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        textLayout.updateContainerSize(bounds.size)
        setNeedsDisplay()
    }

    public override var intrinsicContentSize: CGSize {
        fittingSize(proposedWidth: 0)
    }

    public override func sizeThatFits(_ size: CGSize) -> CGSize {
        fittingSize(proposedWidth: size.width)
    }
    #elseif canImport(AppKit)
    public override func draw(_ dirtyRect: CGRect) {
        guard let context = NSGraphicsContext.current?.cgContext else {
            return
        }

        textLayout.draw(in: context, bounds: bounds, drawingOffset: effectiveDrawingOffset)
    }

    public override func layout() {
        super.layout()
        textLayout.updateContainerSize(bounds.size)
        needsDisplay = true
    }

    public override var intrinsicContentSize: NSSize {
        fittingSize(proposedWidth: 0)
    }

    public func sizeThatFits(_ size: CGSize) -> CGSize {
        fittingSize(proposedWidth: size.width)
    }
    #endif
}

@MainActor
private final class NumericTextOverlayView: PlatformView {
    private let textLayout: TextKitTextLayout
    private let containerBounds: CGRect
    private let drawingOffset: CGPoint

    init(snapshot: NumericTextSnapshot) {
        textLayout = snapshot.textLayout
        containerBounds = snapshot.containerBounds
        drawingOffset = snapshot.drawingOffset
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

    var opacityForAnimation: Float {
        get {
            animationLayer.opacity
        }
        set {
            let clampedOpacity = min(max(newValue, 0), 1)
            #if canImport(UIKit)
            alpha = CGFloat(clampedOpacity)
            #elseif canImport(AppKit)
            alphaValue = CGFloat(clampedOpacity)
            #endif
            animationLayer.opacity = clampedOpacity
        }
    }

    var animationLayer: CALayer {
        #if canImport(UIKit)
        layer
        #elseif canImport(AppKit)
        wantsLayer = true
        if let layer {
            return layer
        }

        let layer = CALayer()
        self.layer = layer
        return layer
        #endif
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
        #if canImport(UIKit)
        guard let context = UIGraphicsGetCurrentContext() else {
            return
        }
        #elseif canImport(AppKit)
        guard let context = NSGraphicsContext.current?.cgContext else {
            return
        }
        #endif

        textLayout.draw(in: context, bounds: containerBounds, drawingOffset: drawingOffset)
    }
}

private extension NSValue {
    static func numericTextTransitionValue(point: CGPoint) -> NSValue {
        #if canImport(UIKit)
        NSValue(cgPoint: point)
        #elseif canImport(AppKit)
        NSValue(point: point)
        #endif
    }
}

#if DEBUG
import SwiftUI
@MainActor
private final class NumericTextTransitionCountingPreviewView: PlatformView {
    private let textView = NumericTextTransitionView(
        text: "for: 0s",
        transition: .roll()
    )
    private var timer: Timer?
    private var count = 0
    fileprivate static var previewSize: CGSize {
        let textView = NumericTextTransitionView(
            text: "for: 00s",
            transition: .roll()
        )
        #if canImport(UIKit)
        textView.setRenderingAttributes(
            font: .monospacedSystemFont(ofSize: 32, weight: .semibold),
            textColor: .label
        )
        #elseif canImport(AppKit)
        textView.setRenderingAttributes(
            font: .monospacedSystemFont(ofSize: 32, weight: .semibold),
            textColor: .labelColor
        )
        #endif

        let intrinsicSize = textView.intrinsicContentSize
        return CGSize(
            width: max(180, ceil(intrinsicSize.width)),
            height: ceil(intrinsicSize.height)
        )
    }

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
        count += 1000
        textView.text = "for: \(count)s"
    }

    #if canImport(UIKit)
    override var intrinsicContentSize: CGSize {
        Self.previewSize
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
        Self.previewSize
    }

    override func layout() {
        super.layout()
        textView.frame = bounds
    }
    #endif
}

#Preview("Counting Up") {
    NumericTextTransitionCountingPreviewView(
        frame: CGRect(
            origin: .zero,
            size: NumericTextTransitionCountingPreviewView.previewSize
        )
    )
}
#endif
#endif
