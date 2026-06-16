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
    }

    public required init?(coder: NSCoder) {
        text = ""
        transition = .automatic
        super.init(coder: coder)
        allowsTextAttachmentView = true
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
        let size = Self.measure(text: text, font: font)
        return CGRect(origin: CGPoint(x: 0, y: font.descender), size: size)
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
        transitionView.frame = CGRect(
            origin: .zero,
            size: attachment.attachmentBounds(
                for: [
                    .font: attachment.renderingFont,
                    .foregroundColor: attachment.renderingTextColor
                ],
                location: location,
                textContainer: nil,
                proposedLineFragment: .zero,
                position: .zero
            ).size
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
            }
            transitionView.text = text
            transitionView.frame = CGRect(
                origin: transitionView.frame.origin,
                size: transitionView.intrinsicContentSize
            )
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
            transitionView.frame = CGRect(
                origin: transitionView.frame.origin,
                size: transitionView.intrinsicContentSize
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
#endif
