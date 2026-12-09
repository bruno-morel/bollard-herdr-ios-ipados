import SwiftUI
import UIKit

/// The face Chat's conversation is set in. Code, paths and diffs stay
/// monospaced whatever the choice: their columns are measured in it.
enum ChatFontOption: String, CaseIterable, Identifiable, Sendable {
    case system
    case rounded
    case serif
    case monospaced
    case ibmPlexMono = "ibm-plex-mono"
    case menlo
    case courierNew = "courier-new"

    var id: Self { self }

    var title: String {
        switch self {
        case .system: String(localized: "System")
        case .rounded: String(localized: "Rounded")
        case .serif: String(localized: "Serif")
        case .monospaced: String(localized: "Monospaced")
        case .ibmPlexMono: TerminalFontOption.ibmPlexMono.title
        case .menlo: TerminalFontOption.menlo.title
        case .courierNew: TerminalFontOption.courierNew.title
        }
    }

    var design: Font.Design {
        switch self {
        case .system: .default
        case .rounded: .rounded
        case .serif: .serif
        case .monospaced, .ibmPlexMono, .menlo, .courierNew: .monospaced
        }
    }
    private var faceName: String? {
        switch self {
        case .ibmPlexMono: "IBMPlexMono"
        case .menlo: "Menlo-Regular"
        case .courierNew: "CourierNewPSMT"
        default: nil
        }
    }

    var usesNamedFace: Bool { faceName != nil }

    @MainActor private static let installedFaces: [Self: UIFont] = {
        _ = TerminalFontCatalog.registerBundledFonts()
        return Dictionary(uniqueKeysWithValues: allCases.compactMap { option in
            guard let name = option.faceName, let font = UIFont(name: name, size: 17) else { return nil }
            return (option, font)
        })
    }()

    @MainActor static var available: [Self] {
        allCases.filter { !$0.usesNamedFace || installedFaces[$0] != nil }
    }

    @MainActor func namedFont(size: CGFloat) -> UIFont? {
        guard usesNamedFace else { return nil }
        return Self.installedFaces[self]?.withSize(size)
    }

    @MainActor func draftFont(from preferred: UIFont, size: CGFloat?) -> UIFont {
        let points = size ?? preferred.pointSize
        if let named = namedFont(size: points) { return named }
        let design: UIFontDescriptor.SystemDesign
        switch self {
        case .rounded: design = .rounded
        case .serif: design = .serif
        case .system: return size.map { preferred.withSize($0) } ?? preferred
        default: design = .monospaced
        }
        return UIFont(descriptor: preferred.fontDescriptor.withDesign(design) ?? preferred.fontDescriptor, size: points)
    }

    @MainActor func readingFont(size: CGFloat) -> Font {
        if usesNamedFace, let font = namedFont(size: size) { return Font(font) }
        return .system(size: size, design: design)
    }
}

/// Chat's text size and font, kept apart from the terminal's. The size is
/// relative to Dynamic Type. The compact choices extend below its native floor.
enum ChatTextSettings {
    static let sizeOffsetKey = "chat.text-size-offset"
    static let fontKey = "chat.font"
    static let foldedReductionKey = "chat.folded-display-reduction"
    static let defaultFoldedReduction = 20
    static let foldedReductionRange = 0...50

    static func foldedScale(reduction: Int, isPhone: Bool, hasSideToolbar: Bool, hasDivision: Bool?) -> CGFloat {
        guard isPhone, hasSideToolbar, hasDivision == false else { return 1 }
        let percent = min(max(reduction, foldedReductionRange.lowerBound), foldedReductionRange.upperBound)
        return CGFloat(100 - percent) / 100
    }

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

    /// At 12 pt, use half the original vertical space. Larger accessibility
    /// sizes retain the full gaps, and the text itself can grow beyond them.
    static func verticalSpacingScale(bodyPoints: CGFloat) -> CGFloat {
        min(1, bodyPoints / 24)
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
        if font.usesNamedFace { content } else { content.fontDesign(isCode ? .monospaced : font.design) }
    }
}

/// The Questions pane is a sibling of the timeline, so it needs the same
/// reading preferences at its own root, including for a helper's native card.
struct QuestionsReadingPreferences: ViewModifier {
    @AppStorage(ChatTextSettings.sizeOffsetKey) private var offset = ChatTextSettings.defaultSizeOffset
    @AppStorage(ChatTextSettings.fontKey) private var face = ChatFontOption.system
    @Environment(\.dynamicTypeSize) private var systemSize
    @Environment(\.foldedReadingScale) private var foldedScale

    func body(content: Content) -> some View {
        let size = ChatTextSettings.size(system: systemSize, offset: offset)
        let scale = ChatTextSettings.scale(offset: offset) * foldedScale
        let points = ChatTextSettings.bodyPointSize(at: size) * scale
        content
            .modifier(ChatFontDesign())
            .environment(\.chatFont, face)
            .environment(\.chatReadingScale, scale)
            .environment(\.chatVerticalSpacingScale, ChatTextSettings.verticalSpacingScale(bodyPoints: points))
            .dynamicTypeSize(size)
    }
}

/// Visible rows share one preference. A change updates their text in place.
@Observable @MainActor
final class ChatReadingScale {
    var value: CGFloat = 1
}

extension EnvironmentValues {
    @Entry var foldedReadingScale: CGFloat = 1
    @Entry var chatReadingScale: CGFloat = 1
    @Entry var chatVerticalSpacingScale: CGFloat? = nil
}

/// Resolves prose and activity text against the same reading preferences.
@MainActor
struct ChatReadingFonts: DynamicProperty {
    @Environment(\.chatReadingScale) var scale
    @Environment(\.dynamicTypeSize) private var category

    @Environment(\.chatFont) private var face
    var usesExplicitFont: Bool { scale != 1 || face.usesNamedFace }

    func font(_ style: Font.TextStyle, _ uiStyle: UIFont.TextStyle) -> Font {
        guard usesExplicitFont else { return .system(style) }
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(category))
        return face.readingFont(size: UIFont.preferredFont(forTextStyle: uiStyle, compatibleWith: traits).pointSize * scale)
    }

    @Environment(\.chatVerticalSpacingScale) private var verticalSpacingScale

    func spacing(_ points: CGFloat) -> CGFloat { points * (verticalSpacingScale ?? 1) }

    /// The entire command line is tappable. Keep small labels compact and
    /// give accessibility text sizes a larger minimum target.
    var activityButtonHeight: CGFloat { category.isAccessibilitySize ? 44 : max(24, spacing(36)) }

    var body: Font { font(.body, .body) }
    var caption: Font { font(.caption, .caption1) }
    var caption2: Font { font(.caption2, .caption2) }
    var callout: Font { font(.callout, .callout) }
    var footnote: Font { font(.footnote, .footnote) }
    var subheadline: Font { font(.subheadline, .subheadline) }
}
