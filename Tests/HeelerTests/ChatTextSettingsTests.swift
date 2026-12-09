import BollardDashboard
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

    @Test func onlyTheFoldedPhoneUsesTheReduction() {
        for percent in [0, 20, 50] {
            let folded = ChatTextSettings.foldedScale(reduction: percent, isPhone: true, hasSideToolbar: true, hasDivision: false)
            #expect(folded == CGFloat(100 - percent) / 100)
            for (phone, sideBar, division) in [(true, true, Optional(true)), (true, true, nil),
                                               (true, false, false), (false, true, false)] {
                #expect(ChatTextSettings.foldedScale(reduction: percent, isPhone: phone,
                    hasSideToolbar: sideBar, hasDivision: division) == 1)
            }
        }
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

    @MainActor @Test func developerFacesResolveAndApplyToTheDraft() throws {
        #expect(ChatFontOption.available.contains(.ibmPlexMono))
        let editor = AgentComposerUITextView()
        editor.text = "Keep my reply"
        for option in ChatFontOption.available where option.usesNamedFace {
            let face = try #require(option.namedFont(size: 9))
            #expect(face.fontDescriptor.symbolicTraits.contains(.traitMonoSpace))
            editor.updateMonospaced(false, bodyPoints: 9, fontOption: option)
            #expect(editor.font?.fontName == face.fontName)
            #expect(editor.font?.pointSize == 9)
            #expect(editor.text == "Keep my reply")
        }
    }

    @MainActor @Test func compactActivityDetailsReflowWithTheChatSize() throws {
        let text = String(repeating: "Checking the result of a command. ", count: 16)
        let row = ChatRow(id: .entry(ChatEntryID("thought")), content: .reasoning(ChatReasoning(text: text)),
                          revision: 1, topSpacing: 0)
        func height(_ scale: CGFloat) throws -> Int {
            let reading = ChatReadingScale()
            reading.value = scale
            let actions = ChatRowActions(toggle: { _ in }, loadOlder: {}, copy: { _ in }, selectText: { _ in }, missingOutputText: "")
            let view = ChatRowView(row: row, isExpanded: true, actions: actions, readingScale: reading)
                .environment(\.chatFont, .ibmPlexMono).dynamicTypeSize(.xSmall).frame(width: 280)
            return try #require(ImageRenderer(content: view).cgImage).height
        }
        #expect(try height(ChatTextSettings.scale(offset: -9)) < height(1))
    }

    @MainActor @Test func nativeQuestionChoicesAndCommandPreviewsUseTheConversationSize() throws {
        let suite = "QuestionsReadingTests-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(ChatFontOption.ibmPlexMono.rawValue, forKey: ChatTextSettings.fontKey)

        func render(_ content: some View, offset: Int, system: DynamicTypeSize = .large, foldedScale: CGFloat = 1) throws -> CGImage {
            defaults.set(offset, forKey: ChatTextSettings.sizeOffsetKey)
            let sample = content.fixedSize().modifier(QuestionsReadingPreferences())
                .environment(\.foldedReadingScale, foldedScale).defaultAppStorage(defaults).dynamicTypeSize(system)
            return try #require(ImageRenderer(content: sample).cgImage)
        }

        let choice = BlockedOptionRow(label: "Yes, proceed with this command", mark: .choice(true)) {}
        let primary = BlockedPrimaryButton(title: "Submit these answers") {}
        let command = BlockedCodeBox(text: "swift test --filter Questions", isCommand: true)
        for sample in [AnyView(choice), AnyView(primary), AnyView(command)] {
            let smallest = try render(sample, offset: -9)
            let compact = try render(sample, offset: -5)
            let regular = try render(sample, offset: 0)
            #expect(smallest.width < compact.width)
            #expect(compact.width < regular.width)
            #expect(try render(sample, offset: -9, foldedScale: 0.5).width < smallest.width)
        }
        #expect(try render(choice, offset: -9).height >= 44)
        #expect(try render(primary, offset: -9).height >= 44)
        #expect(try render(choice, offset: -9, foldedScale: 0.5).height >= 44)
        let draft = AgentComposerUITextView()
        draft.text = "Keep this answer while unfolding"
        for scale in [CGFloat(0.5), 1] {
            draft.updateMonospaced(false, bodyPoints: ChatTextSettings.points(system: .large, offset: -9) * scale)
            #expect(draft.font?.pointSize == 8 * scale)
            #expect(draft.text == "Keep this answer while unfolding")
        }
        if ChatTextSettings.bodyPointSize(at: .accessibility2) > ChatTextSettings.bodyPointSize(at: .large) {
            #expect(try render(choice, offset: 0, system: .accessibility2).width > render(choice, offset: 0).width)
        }
    }

    @MainActor @Test func compactCommandHeadersFitBetweenReplies() throws {
        let reply = ChatRow.Content.assistant(source: "Ready", blocks: ChatMarkdown.blocks(from: "Ready"))
        let group = ChatRow.Content.toolGroup(ChatToolGroup(
            summary: "Ran 3 commands", kind: .command, added: nil, removed: nil,
            failed: 0, isRunning: false, calls: 3, isOpen: false))
        let command = ChatRow.Content.tool(ChatToolActivity(kind: .command, name: "Shell", title: "pwd", status: .succeeded))
        let reading = ChatReadingScale()
        let actions = ChatRowActions(toggle: { _ in }, loadOlder: {}, copy: { _ in }, selectText: { _ in }, missingOutputText: "")
        func height(_ content: ChatRow.Content, after previous: ChatRow.Content, size: DynamicTypeSize) throws -> Int {
            let row = ChatRow(id: .entry(ChatEntryID("activity")), content: content, revision: 1,
                              topSpacing: ChatRowBuilder.spacing(before: content, after: previous))
            let view = ChatRowView(row: row, isExpanded: false, actions: actions, readingScale: reading)
                .dynamicTypeSize(size).frame(width: 280)
            return try #require(ImageRenderer(content: view).cgImage).height
        }
        reading.value = 12 / ChatTextSettings.bodyPointSize(at: .xSmall)
        let groupHeight = try height(group, after: reply, size: .xSmall)
        let commandHeight = try height(command, after: group, size: .xSmall)
        #expect((24...26).contains(groupHeight))
        #expect((24...25).contains(commandHeight))
        #expect(ChatRowBuilder.spacing(before: reply, after: command) == 4)
        reading.value = 1
        #expect(try height(group, after: reply, size: .accessibility1) >= 44)
    }

    @MainActor @Test func aQueuedFollowUpScalesItsGapIndependentlyOfTextWrapping() throws {
        let echo = ChatPendingEcho(id: UUID(), text: "Next", state: .queued)
        let content = ChatRow.Content.pending(echo)
        let command = ChatRow.Content.tool(ChatToolActivity(kind: .command, name: "Shell", title: "pwd", status: .succeeded))
        let gap = ChatRowBuilder.spacing(before: content, after: command)
        #expect(gap == ChatRowBuilder.spacing(before: .user(ChatUserMessage(text: "Next", delivery: .queued)), after: command))
        #expect(gap < ChatRowBuilder.spacing(before: .user(ChatUserMessage(text: "Next")), after: command))

        let actions = ChatRowActions(toggle: { _ in }, loadOlder: {}, copy: { _ in }, selectText: { _ in }, missingOutputText: "")
        for size in [CGFloat(8), 12, 24] {
            let reading = ChatReadingScale()
            reading.value = size / ChatTextSettings.bodyPointSize(at: .large)
            func height(gap: CGFloat) throws -> Int {
                let row = ChatRow(id: .pending(echo.id), content: content, revision: 1, topSpacing: gap)
                let view = ChatRowView(row: row, isExpanded: false, actions: actions, readingScale: reading)
                    .dynamicTypeSize(.large).frame(width: 240)
                return try #require(ImageRenderer(content: view).cgImage).height
            }
            let renderedGap = try height(gap: gap) - height(gap: 0)
            #expect(abs(CGFloat(renderedGap) - gap * min(1, size / 24)) <= 1)
        }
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
            let half = try imageHeight(ChatTextSettings.scale(offset: -9) * 0.5)
            let native = try imageHeight(1)
            #expect(half < compact)
            #expect(compact < native)
        }
    }
}
