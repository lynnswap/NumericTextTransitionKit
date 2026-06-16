# NumericTextTransitionKit

NumericTextTransitionKit is a Swift package for numeric text transitions in
UIKit and AppKit. It accepts full text values and animates only the numeric
characters that change.

## Requirements

- Swift 6.3+
- iOS 18+
- macOS 15+
- Mac Catalyst 18+
- tvOS 18+
- visionOS 2+

## Usage

### View

Use `NumericTextTransitionView` when text contains numbers that should animate
between updates.

```swift
import NumericTextTransitionKit

let durationView = NumericTextTransitionView()
durationView.transition = .slide(duration: 0.28, edge: .top)

durationView.text = "for: 10s"
durationView.text = "for: 11s"
```

Only the changed numeric characters transition. Non-numeric text updates
normally.

### Attributed Text

Use `NumericTextTransitionAttachment` when text with numeric transitions needs
to live inside a TextKit 2 attributed text flow.

```swift
import NumericTextTransitionKit

let attachment = NumericTextTransitionAttachment(
    text: "Build #42 finished in 10s",
    transition: .fade(duration: 0.2)
)

if let textContentStorage = textLayoutManager.textContentManager as? NSTextContentStorage {
    textContentStorage.performEditingTransaction {
        textContentStorage.attributedString = attachment.attributedString
    }
}
attachment.text = "Build #43 finished in 11s"
```

## Build

Build the package with SwiftPM:

```bash
swift build --build-system swiftbuild
```

## License

NumericTextTransitionKit is available under the MIT license. See `LICENSE` for
details.
