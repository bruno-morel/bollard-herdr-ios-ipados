import SwiftUI
import UIKit

/// The face Chat's conversation is set in. Code, paths and diffs stay
/// monospaced whatever the choice: their columns are measured in it.
enum ChatFontOption: String, CaseIterable, Identifiable, Sendable {
    case system
    case rounded
    case serif
    case monospaced

    var id: Self { self }

    var title: String {
        switch self {
        case .system: String(localized: "System")
        case .rounded: String(localized: "Rounded")
        case .serif: String(localized: "Serif")
        case .monospaced: String(localized: "Monospaced")
        }
    }

    var design: Font.Design {
        switch self {
        case .system: .default
        case .rounded: .rounded
        case .serif: .serif
        case .monospaced: .monospaced
        }
    }
}

/// Chat's text size and font, kept apart from the terminal's. The size is
/// relative to Dynamic Type. The compact choices extend below its native floor.
enum ChatTextSettings {
    static let sizeOffsetKey = "chat.text-size-offset"
    static let fontKey = "chat.font"

    /// Two steps below the system, body 15 pt at the default Large: the
    /// conversation is dense reading, and one step barely shows.
    static let defaultSizeOffset = -2
    static let sizeOffsetRange = -9...3
    // The original seven positions retain their Dynamic Type categories.
    private static let nativeOffsets = -3...3

    static func scale(offset: Int) -> CGFloat {
        guard offset < nativeOffsets.lowerBound else { return 1 }
        // The six compact choices are 8–13 pt at the smallest native category.
        let compactPoints = 8 + max(sizeOffsetRange.lowerBound, offset) - sizeOffsetRange.lowerBound
        return CGFloat(compactPoints) / bodyPointSize(at: .xSmall)
    }

    static func points(system: DynamicTypeSize, offset: Int) -> CGFloat {
        bodyPointSize(at: size(system: system, offset: offset)) * scale(offset: offset)
    }

    /// System sizes at either end of Dynamic Type can resolve to the same point size.
    static func choices(system: DynamicTypeSize, selected: Int) -> [Int] {
        var choices: [Int] = []
        for offset in sizeOffsetRange {
            if let last = choices.last, points(system: system, offset: last) == points(system: system, offset: offset) {
                if offset == selected { choices[choices.count - 1] = offset }
            } else {
                choices.append(offset)
            }
        }
        return choices
    }

    /// The system's size moved by `offset` steps, held within Dynamic Type.
    static func size(system: DynamicTypeSize, offset: Int) -> DynamicTypeSize {
        let sizes = DynamicTypeSize.allCases
        let current = sizes.firstIndex(of: system) ?? sizes.startIndex
        let clampedOffset = min(max(offset, nativeOffsets.lowerBound), nativeOffsets.upperBound)
        let index = min(max(current + clampedOffset, sizes.startIndex), sizes.index(before: sizes.endIndex))
        return sizes[index]
    }

    /// The body text's size at `size`, as Settings shows it.
    static func bodyPointSize(at size: DynamicTypeSize) -> CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
        return UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits).pointSize
    }
}

/// Chat's font as a UIKit trait, so the timeline's hosted cells read it
/// from their trait collection, like the text size, and a change reaches
/// every cell and re-measures it on the same path.
struct ChatFontTrait: UITraitDefinition {
    static let defaultValue = ChatFontOption.system
    static let identifier = "dev.bybee.heeler.chat-font"
    static let name = "ChatFont"
}

extension UITraitCollection {
    var chatFont: ChatFontOption { self[ChatFontTrait.self] }
}

extension UIMutableTraits {
    var chatFont: ChatFontOption {
        get { self[ChatFontTrait.self] }
        set { self[ChatFontTrait.self] = newValue }
    }
}

private struct ChatFontEnvironmentKey: EnvironmentKey, UITraitBridgedEnvironmentKey {
    static let defaultValue = ChatFontOption.system

    static func read(from traitCollection: UITraitCollection) -> ChatFontOption {
        traitCollection.chatFont
    }

    static func write(to mutableTraits: inout UIMutableTraits, value: ChatFontOption) {
        mutableTraits.chatFont = value
    }
}

extension EnvironmentValues {
    var chatFont: ChatFontOption {
        get { self[ChatFontEnvironmentKey.self] }
        set { self[ChatFontEnvironmentKey.self] = newValue }
    }
}

/// Sets Chat's font on its content, from the environment the timeline's
/// cells bridge from their traits, or the monospaced design for code.
struct ChatFontDesign: ViewModifier {
    var isCode = false
    @Environment(\.chatFont) private var font

    func body(content: Content) -> some View {
        content.fontDesign(isCode ? .monospaced : font.design)
    }
}

/// Visible rows share one preference. A change updates their text in place.
@Observable @MainActor
final class ChatReadingScale {
    var value: CGFloat = 1
}

extension EnvironmentValues {
    @Entry var chatReadingScale: CGFloat = 1
}

/// Keeps Markdown's relative styles when the reader chooses a size below the native range.
struct ChatReadingFonts: DynamicProperty {
    @Environment(\.chatReadingScale) var scale
    @Environment(\.dynamicTypeSize) private var category

    func font(_ style: Font.TextStyle, _ uiStyle: UIFont.TextStyle) -> Font {
        guard scale != 1 else { return .system(style) }
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(category))
        return .system(size: UIFont.preferredFont(forTextStyle: uiStyle, compatibleWith: traits).pointSize * scale)
    }

    var body: Font { font(.body, .body) }
    var subheadline: Font { font(.subheadline, .subheadline) }
}
