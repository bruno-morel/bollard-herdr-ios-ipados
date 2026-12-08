import SwiftUI
import Testing
import UIKit

@testable import Heeler

@Suite("Chat text settings")
struct ChatTextSettingsTests {
    @Test func theOffsetStepsFromTheSystemSize() {
        #expect(ChatTextSettings.size(system: .large, offset: 0) == .large)
        #expect(ChatTextSettings.size(system: .large, offset: ChatTextSettings.defaultSizeOffset) < .large)
        #expect(ChatTextSettings.size(system: .large, offset: 2) == .xxLarge)
        #expect(ChatTextSettings.size(system: .accessibility1, offset: -1) == .xxxLarge)
    }

    @Test func theSizeStaysWithinDynamicType() {
        #expect(ChatTextSettings.size(system: .xSmall, offset: -3) == .xSmall)
        #expect(ChatTextSettings.size(system: .accessibility5, offset: 3) == .accessibility5)
        // An offset stored past the range counts as its end.
        #expect(ChatTextSettings.size(system: .large, offset: -10) == .xSmall)
        #expect(ChatTextSettings.size(system: .large, offset: 10) == .xxxLarge)
    }

    @Test func theBodySizeReadsAsPoints() {
        #expect(ChatTextSettings.bodyPointSize(at: .large) == 17)
        // Designed for iPad on Mac can report the same system body font in every category.
        let small: CGFloat = ProcessInfo.processInfo.isiOSAppOnMac
            ? UIFont.preferredFont(forTextStyle: .body, compatibleWith: UITraitCollection(preferredContentSizeCategory: .small)).pointSize
            : 15
        #expect(ChatTextSettings.bodyPointSize(at: .small) == small)
    }

    @Test func compactChoicesAreDistinctAndPreserveStoredSizes() {
        let sizes = (-9 ... -4).map { ChatTextSettings.points(system: .large, offset: $0) }
        #expect(sizes.map { Int($0.rounded()) } == Array(8...13))
        #expect(ChatTextSettings.points(system: .large, offset: -2) == ChatTextSettings.bodyPointSize(at: .small))
        let larger = ChatTextSettings.points(system: .accessibility3, offset: -5)
        #expect(larger >= 12)
        if !ProcessInfo.processInfo.isiOSAppOnMac { #expect(larger > 12) }
        let choices = ChatTextSettings.choices(system: .xSmall, selected: -2)
        #expect(choices.contains(-2))
        let points = choices.map { ChatTextSettings.points(system: .xSmall, offset: $0) }
        #expect(points == Set(points).sorted())
    }

    @MainActor @Test func compactDraftKeepsItsTextAndGetsTheSelectedFont() {
        let editor = AgentComposerUITextView()
        editor.text = "Keep my reply"
        editor.updateMonospaced(false, bodyPoints: 9)
        #expect(editor.font?.pointSize == 9)
        #expect(editor.text == "Keep my reply")
        editor.updateMonospaced(false, bodyPoints: 13)
        #expect(editor.font?.pointSize == 13)
        #expect(editor.bodySingleLineHeight >= 36)
    }

    @MainActor @Test func compactMarkdownReflowsAtFoldedAndSplitWidths() throws {
        let blocks = ChatMarkdown.blocks(from: String(repeating: "**Important** and `some code` in this reply. ", count: 18))
        for width in [240, 360, 720] {
            func imageHeight(_ scale: CGFloat) throws -> Int {
                let content = ChatMarkdownView(blocks: blocks)
                    .dynamicTypeSize(.xSmall)
                    .environment(\.chatReadingScale, scale)
                    .frame(width: CGFloat(width))
                return try #require(ImageRenderer(content: content).cgImage).height
            }
            let compact = try imageHeight(ChatTextSettings.scale(offset: -9))
            let native = try imageHeight(1)
            #expect(compact < native)
        }
    }
}
