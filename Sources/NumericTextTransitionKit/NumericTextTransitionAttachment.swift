#if canImport(UIKit) || canImport(AppKit)
import Foundation

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

public final class NumericTextTransitionAttachment: NSTextAttachment {
    public var text: String {
        didSet {
            updateStoredBounds(font: renderingFont)
            updateProviders()
        }
    }

    public var transition: NumericTextTransition {
        didSet {
            updateProviders()
        }
    }

    public var attributedString: NSAttributedString {
        NSAttributedString(attachment: self)
    }

    public override var usesTextAttachmentView: Bool {
        true
    }

    private var providers: [WeakAttachmentViewProvider] = []
    fileprivate var renderingFont: PlatformFont = .numericTextTransitionDefault
    fileprivate var renderingTextColor: PlatformColor = .numericTextTransitionDefaultText

    public init(
        text: String = "",
        transition: NumericTextTransition = .automatic
    ) {
        self.text = text
        self.transition = transition
        super.init(data: nil, ofType: nil)
        allowsTextAttachmentView = true
        lineLayoutPadding = 0
        updateStoredBounds(font: renderingFont)
    }

    public required init?(coder: NSCoder) {
        text = ""
        transition = .automatic
        super.init(coder: coder)
        allowsTextAttachmentView = true
        lineLayoutPadding = 0
        updateStoredBounds(font: renderingFont)
    }

    public override func attachmentBounds(
        for attributes: [NSAttributedString.Key: Any],
        location: any NSTextLocation,
        textContainer: NSTextContainer?,
        proposedLineFragment: CGRect,
        position: CGPoint
    ) -> CGRect {
        let font = attributes[.font] as? PlatformFont ?? .numericTextTransitionDefault
        let textColor = attributes[.foregroundColor] as? PlatformColor ?? .numericTextTransitionDefaultText
        updateRenderingAttributes(font: font, textColor: textColor)
        let bounds = Self.bounds(text: text, transition: transition, font: font)
        self.bounds = bounds
        return bounds
    }

    public override func viewProvider(
        for parentView: NumericTextTransitionPlatformView?,
        location: any NSTextLocation,
        textContainer: NSTextContainer?
    ) -> NSTextAttachmentViewProvider? {
        let provider = NumericTextTransitionAttachmentViewProvider(
            textAttachment: self,
            parentView: parentView,
            textLayoutManager: textContainer?.textLayoutManager,
            location: location
        )
        register(provider)
        return provider
    }

    #if canImport(UIKit)
    public override func image(
        for bounds: CGRect,
        attributes: [NSAttributedString.Key: Any] = [:],
        location: any NSTextLocation,
        textContainer: NSTextContainer?
    ) -> UIImage? {
        Self.transparentImage
    }
    #elseif canImport(AppKit)
    public override func image(
        for bounds: CGRect,
        attributes: [NSAttributedString.Key: Any] = [:],
        location: any NSTextLocation,
        textContainer: NSTextContainer?
    ) -> NSImage? {
        Self.transparentImage
    }
    #endif

    fileprivate func register(_ provider: NumericTextTransitionAttachmentViewProvider) {
        providers.removeAll { $0.value == nil }
        providers.append(WeakAttachmentViewProvider(provider))
    }

    private func updateProviders() {
        providers.removeAll { $0.value == nil }

        for provider in providers {
            provider.value?.update(text: text, transition: transition)
        }
    }

    private func updateRenderingAttributes(font: PlatformFont, textColor: PlatformColor) {
        let attributesChanged = !font.isEqual(renderingFont) || !textColor.isEqual(renderingTextColor)

        renderingFont = font
        renderingTextColor = textColor
        updateStoredBounds(font: font)

        guard attributesChanged else {
            return
        }

        providers.removeAll { $0.value == nil }
        for provider in providers {
            provider.value?.updateRenderingAttributes()
        }
    }

    private static func measure(text: String, font: PlatformFont) -> CGSize {
        let attributedString = NSAttributedString(string: text, attributes: [.font: font])
        let size = attributedString.boundingRect(
            with: CGSize(width: 10_000, height: CGFloat.greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        ).integral.size

        return CGSize(width: max(size.width, 1), height: max(size.height, 1))
    }

    private func updateStoredBounds(font: PlatformFont) {
        bounds = Self.bounds(text: text, transition: transition, font: font)
    }

    fileprivate var transitionViewDrawingOffset: CGPoint {
        CGPoint(
            x: 0,
            y: Self.verticalAnimationPadding(text: text, transition: transition, font: renderingFont)
        )
    }

    fileprivate static func bounds(text: String, transition: NumericTextTransition, font: PlatformFont) -> CGRect {
        let measuredSize = measure(text: text, font: font)
        let verticalAnimationPadding = verticalAnimationPadding(
            textSize: measuredSize,
            transition: transition
        )

        return CGRect(
            origin: CGPoint(x: 0, y: font.descender - verticalAnimationPadding),
            size: CGSize(
                width: measuredSize.width,
                height: measuredSize.height + verticalAnimationPadding * 2
            )
        )
    }

    private static func verticalAnimationPadding(
        text: String,
        transition: NumericTextTransition,
        font: PlatformFont
    ) -> CGFloat {
        verticalAnimationPadding(
            textSize: measure(text: text, font: font),
            transition: transition
        )
    }

    private static func verticalAnimationPadding(
        textSize: CGSize,
        transition: NumericTextTransition
    ) -> CGFloat {
        switch transition.resolved {
        case .fade:
            return 0
        case .roll:
            return textSize.height
        }
    }

    #if canImport(UIKit)
    private static let transparentImage: UIImage = {
        UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { _ in }
    }()
    #elseif canImport(AppKit)
    private static let transparentImage: NSImage = {
        let image = NSImage(size: NSSize(width: 1, height: 1))
        image.lockFocus()
        NSColor.clear.setFill()
        NSRect(x: 0, y: 0, width: 1, height: 1).fill()
        image.unlockFocus()
        return image
    }()
    #endif
}

private final class NumericTextTransitionAttachmentViewProvider: NSTextAttachmentViewProvider, @unchecked Sendable {
    override init(
        textAttachment: NSTextAttachment,
        parentView: NumericTextTransitionPlatformView?,
        textLayoutManager: NSTextLayoutManager?,
        location: any NSTextLocation
    ) {
        super.init(
            textAttachment: textAttachment,
            parentView: parentView,
            textLayoutManager: textLayoutManager,
            location: location
        )
        tracksTextAttachmentViewBounds = true
    }

    override func loadView() {
        // NSTextAttachmentViewProvider callbacks are nonisolated even though view creation is main-actor UI work.
        let pointer = UInt(bitPattern: unsafe Unmanaged.passUnretained(self).toOpaque())
        MainActor.assumeIsolated {
            let provider = unsafe Unmanaged<NumericTextTransitionAttachmentViewProvider>
                .fromOpaque(UnsafeRawPointer(bitPattern: pointer)!)
                .takeUnretainedValue()
            provider.loadViewOnMainActor()
        }
    }

    @MainActor
    private func loadViewOnMainActor() {
        guard let attachment = textAttachment as? NumericTextTransitionAttachment else {
            view = PlatformView(frame: .zero)
            return
        }

        let transitionView = NumericTextTransitionView(
            text: attachment.text,
            transition: attachment.transition
        )
        transitionView.setRenderingAttributes(
            font: attachment.renderingFont,
            textColor: attachment.renderingTextColor
        )
        transitionView.setDrawingOffset(attachment.transitionViewDrawingOffset)
        transitionView.frame = CGRect(
            origin: .zero,
            size: attachment.bounds.size
        )
        view = transitionView
    }

    func update(text: String, transition: NumericTextTransition) {
        // Keep provider mutation synchronous with TextKit while confining view access to the main actor.
        let pointer = UInt(bitPattern: unsafe Unmanaged.passUnretained(self).toOpaque())
        MainActor.assumeIsolated {
            let provider = unsafe Unmanaged<NumericTextTransitionAttachmentViewProvider>
                .fromOpaque(UnsafeRawPointer(bitPattern: pointer)!)
                .takeUnretainedValue()

            guard let transitionView = provider.view as? NumericTextTransitionView else {
                return
            }

            transitionView.transition = transition
            if let attachment = provider.textAttachment as? NumericTextTransitionAttachment {
                transitionView.setRenderingAttributes(
                    font: attachment.renderingFont,
                    textColor: attachment.renderingTextColor
                )
                transitionView.frame = CGRect(
                    origin: transitionView.frame.origin,
                    size: attachment.bounds.size
                )
                transitionView.setDrawingOffset(attachment.transitionViewDrawingOffset)
            }
            transitionView.text = text
            provider.invalidateAttachmentLayout()
        }
    }

    func updateRenderingAttributes() {
        // Keep provider mutation synchronous with TextKit while confining view access to the main actor.
        let pointer = UInt(bitPattern: unsafe Unmanaged.passUnretained(self).toOpaque())
        MainActor.assumeIsolated {
            let provider = unsafe Unmanaged<NumericTextTransitionAttachmentViewProvider>
                .fromOpaque(UnsafeRawPointer(bitPattern: pointer)!)
                .takeUnretainedValue()

            guard let transitionView = provider.view as? NumericTextTransitionView,
                  let attachment = provider.textAttachment as? NumericTextTransitionAttachment
            else {
                return
            }

            transitionView.setRenderingAttributes(
                font: attachment.renderingFont,
                textColor: attachment.renderingTextColor
            )
            transitionView.setDrawingOffset(attachment.transitionViewDrawingOffset)
            transitionView.frame = CGRect(
                origin: transitionView.frame.origin,
                size: attachment.bounds.size
            )
        }
    }

    private func invalidateAttachmentLayout() {
        guard let textLayoutManager,
              let textContentManager = textLayoutManager.textContentManager,
              let endLocation = textContentManager.location(location, offsetBy: 1),
              let textRange = NSTextRange(location: location, end: endLocation)
        else {
            return
        }

        textLayoutManager.invalidateLayout(for: textRange)
    }
}

private final class WeakAttachmentViewProvider {
    weak var value: NumericTextTransitionAttachmentViewProvider?

    init(_ value: NumericTextTransitionAttachmentViewProvider) {
        self.value = value
    }
}

#if DEBUG
import SwiftUI
@MainActor
private final class NumericTextTransitionAttachmentCountingPreviewView: PlatformView {
    private let textContentStorage = NSTextContentStorage()
    private let textLayoutManager = NSTextLayoutManager()
    private let textContainer = NSTextContainer(size: .zero)
    private let attachment = NumericTextTransitionAttachment(
        text: "0s",
        transition: .roll()
    )
    private var timer: Timer?
    private var count = 0
    fileprivate static var previewSize: CGSize {
        let font = PlatformFont.monospacedDigitSystemFont(ofSize: 28, weight: .semibold)
        let bounds = NumericTextTransitionAttachment.bounds(
            text: "00s",
            transition: .roll(),
            font: font
        )
        return CGSize(width: 360, height: ceil(bounds.height))
    }
    private var attributedText = NSAttributedString()
    private var attachmentRange = NSRange(location: NSNotFound, length: 0)
    private var attachmentViewProviders: [Int: NSTextAttachmentViewProvider] = [:]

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
        textContainer.lineFragmentPadding = 0
        textContentStorage.addTextLayoutManager(textLayoutManager)
        textLayoutManager.textContainer = textContainer

        #if canImport(UIKit)
        backgroundColor = .clear
        isOpaque = false
        applyPreviewText(
            font: .monospacedDigitSystemFont(ofSize: 28, weight: .semibold),
            textColor: .label
        )
        #elseif canImport(AppKit)
        wantsLayer = true
        applyPreviewText(
            font: .monospacedDigitSystemFont(ofSize: 28, weight: .semibold),
            textColor: .labelColor
        )
        #endif

        startCounting()
    }

    private func attributedPreviewText(font: PlatformFont, textColor: PlatformColor) -> NSAttributedString {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: paragraphStyle
        ]
        let attributedString = NSMutableAttributedString(string: "running for: ", attributes: attributes)
        attachmentRange = NSRange(location: attributedString.length, length: 1)
        attributedString.append(attachment.attributedString)
        attributedString.addAttributes(attributes, range: NSRange(location: 0, length: attributedString.length))
        return attributedString
    }

    private func applyPreviewText(font: PlatformFont, textColor: PlatformColor) {
        attributedText = attributedPreviewText(font: font, textColor: textColor)
        textContentStorage.performEditingTransaction {
            textContentStorage.attributedString = attributedText
        }
        invalidateTextLayout()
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
        attachment.text = "\(count)s"
        invalidateTextLayout()
    }

    private func invalidateTextLayout() {
        textLayoutManager.invalidateLayout(for: textContentStorage.documentRange)
        invalidateLayoutAndDisplay()
    }

    private func updateContainerSize() {
        let normalizedSize = CGSize(
            width: max(bounds.width, 1),
            height: max(bounds.height, 1)
        )
        guard textContainer.size != normalizedSize else {
            return
        }
        textContainer.size = normalizedSize
        textLayoutManager.invalidateLayout(for: textContentStorage.documentRange)
    }

    private func layoutFragments() -> [NSTextLayoutFragment] {
        updateContainerSize()

        let documentRange = textContentStorage.documentRange
        textLayoutManager.ensureLayout(for: documentRange)

        var fragments: [NSTextLayoutFragment] = []
        textLayoutManager.enumerateTextLayoutFragments(
            from: documentRange.location,
            options: []
        ) { layoutFragment in
            fragments.append(layoutFragment)
            return true
        }
        return fragments
    }

    private func contentOffset(for fragments: [NSTextLayoutFragment]) -> CGPoint {
        let contentRect = fragments.reduce(CGRect.null) { partialResult, fragment in
            partialResult.union(fragment.layoutFragmentFrame)
        }
        guard contentRect.isNull == false else {
            return .zero
        }

        return CGPoint(
            x: 0,
            y: floor(max(0, (bounds.height - contentRect.height) / 2) - contentRect.minY)
        )
    }

    private func drawTextLayout() {
        let fragments = layoutFragments()
        let offset = contentOffset(for: fragments)

        #if canImport(UIKit)
        guard let context = UIGraphicsGetCurrentContext() else {
            return
        }
        #elseif canImport(AppKit)
        guard let context = NSGraphicsContext.current?.cgContext else {
            return
        }
        #endif

        for fragment in fragments {
            let origin = CGPoint(
                x: fragment.layoutFragmentFrame.minX + offset.x,
                y: fragment.layoutFragmentFrame.minY + offset.y
            )
            fragment.draw(at: origin, in: context)
        }
    }

    private func syncAttachmentViews() {
        let fragments = layoutFragments()
        let offset = contentOffset(for: fragments)
        var visibleProviderKeys = Set<Int>()

        for fragment in fragments {
            for provider in attachmentViewProviders(in: fragment) {
                let providerKey = textContentStorage.offset(
                    from: textContentStorage.documentRange.location,
                    to: provider.location
                )
                visibleProviderKeys.insert(providerKey)

                guard let attachmentView = provider.view else {
                    continue
                }

                let attachmentFrame = fragment.frameForTextAttachment(at: provider.location)
                guard attachmentFrame.isEmpty == false else {
                    continue
                }

                let targetFrame = CGRect(
                    x: fragment.layoutFragmentFrame.minX + offset.x + attachmentFrame.minX,
                    y: fragment.layoutFragmentFrame.minY + offset.y + attachmentFrame.minY,
                    width: attachmentFrame.width,
                    height: attachmentFrame.height
                ).integral

                if !subviews.contains(where: { $0 === attachmentView }) {
                    attachmentView.frame = targetFrame
                    addSubview(attachmentView)
                } else if attachmentView.frame != targetFrame {
                    attachmentView.frame = targetFrame
                }
            }
        }

        let staleProviderKeys = attachmentViewProviders.keys.filter { !visibleProviderKeys.contains($0) }
        for providerKey in staleProviderKeys {
            attachmentViewProviders[providerKey]?.view?.removeFromSuperview()
            attachmentViewProviders.removeValue(forKey: providerKey)
        }
    }

    private func attachmentViewProviders(in fragment: NSTextLayoutFragment) -> [NSTextAttachmentViewProvider] {
        if !fragment.textAttachmentViewProviders.isEmpty {
            return fragment.textAttachmentViewProviders
        }

        let fragmentRange = nsRange(for: fragment.rangeInElement)
        guard fragmentRange.length > 0 else {
            return []
        }

        guard NSIntersectionRange(fragmentRange, attachmentRange).length > 0,
              let location = textLocation(forUTF16Offset: attachmentRange.location)
        else {
            return []
        }

        if let provider = attachmentViewProviders[attachmentRange.location],
           provider.textAttachment === attachment {
            return [provider]
        }

        guard let provider = attachment.viewProvider(
            for: self,
            location: location,
            textContainer: textContainer
        ) else {
            return []
        }

        attachmentViewProviders[attachmentRange.location] = provider
        return [provider]
    }

    private func textLocation(forUTF16Offset offset: Int) -> (any NSTextLocation)? {
        textContentStorage.location(
            textContentStorage.documentRange.location,
            offsetBy: min(max(offset, 0), attributedText.length)
        )
    }

    private func nsRange(for textRange: NSTextRange) -> NSRange {
        let location = textContentStorage.offset(
            from: textContentStorage.documentRange.location,
            to: textRange.location
        )
        let length = textContentStorage.offset(
            from: textRange.location,
            to: textRange.endLocation
        )
        return clampedRange(NSRange(location: location, length: length))
    }

    private func clampedRange(_ range: NSRange) -> NSRange {
        let location = min(max(range.location, 0), attributedText.length)
        let upperBound = min(max(NSMaxRange(range), location), attributedText.length)
        return NSRange(location: location, length: upperBound - location)
    }

    private func invalidateLayoutAndDisplay() {
        #if canImport(UIKit)
        setNeedsLayout()
        setNeedsDisplay()
        #elseif canImport(AppKit)
        needsLayout = true
        needsDisplay = true
        #endif
    }

    #if canImport(UIKit)
    override var intrinsicContentSize: CGSize {
        Self.previewSize
    }

    override func draw(_ rect: CGRect) {
        drawTextLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        syncAttachmentViews()
    }
    #elseif canImport(AppKit)
    override var isFlipped: Bool {
        true
    }

    override var intrinsicContentSize: NSSize {
        Self.previewSize
    }

    override func draw(_ dirtyRect: NSRect) {
        drawTextLayout()
    }

    override func layout() {
        super.layout()
        syncAttachmentViews()
    }
    #endif
}

#Preview("Attachment Counting Up") {
    NumericTextTransitionAttachmentCountingPreviewView(
        frame: CGRect(
            origin: .zero,
            size: NumericTextTransitionAttachmentCountingPreviewView.previewSize
        )
    )
}
#endif
#endif
