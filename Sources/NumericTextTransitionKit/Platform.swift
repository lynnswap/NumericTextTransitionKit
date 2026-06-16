#if canImport(UIKit)
import UIKit

public typealias NumericTextTransitionPlatformView = UIView
typealias PlatformView = NumericTextTransitionPlatformView
typealias PlatformFont = UIFont
typealias PlatformColor = UIColor

extension PlatformFont {
    static var numericTextTransitionDefault: PlatformFont {
        preferredFont(forTextStyle: .body)
    }
}

extension PlatformColor {
    static var numericTextTransitionDefaultText: PlatformColor {
        label
    }
}
#elseif canImport(AppKit)
import AppKit

public typealias NumericTextTransitionPlatformView = NSView
typealias PlatformView = NumericTextTransitionPlatformView
typealias PlatformFont = NSFont
typealias PlatformColor = NSColor

extension PlatformFont {
    static var numericTextTransitionDefault: PlatformFont {
        systemFont(ofSize: systemFontSize)
    }
}

extension PlatformColor {
    static var numericTextTransitionDefaultText: PlatformColor {
        labelColor
    }
}
#endif

import Foundation

extension CGRect {
    var numericTextTransitionPixelAligned: CGRect {
        CGRect(
            x: floor(origin.x),
            y: floor(origin.y),
            width: ceil(width),
            height: ceil(height)
        )
    }

    func numericTextTransitionExpanded(dx: CGFloat = 1, dy: CGFloat = 1) -> CGRect {
        insetBy(dx: -dx, dy: -dy).numericTextTransitionPixelAligned
    }
}
