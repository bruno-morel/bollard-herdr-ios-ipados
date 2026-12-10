import SwiftUI
import Testing
import UIKit

@testable import Heeler

@MainActor
@Suite("Stream message field spacing", .serialized)
struct StreamComposerSpacingTests {
    // Measure the production view with real editor and menus, using local sample data.
    private func height(width: CGFloat, keyboard: AgentComposerKeyboardPresentation = .hidden,
                        questions: Bool = false, draft: String = "") -> CGFloat {
        let store = AgentComposerStore(target: "sample", initialStatus: .working) { _ in
            throw TransportError.cancelled
        }
        store.applyEditorDraft(draft, selection: NSRange(location: 0, length: 0))
        let view = sampleComposer(store: store, presentation: .constant(keyboard))
            .environment(\.insideStreamPane, true)
            .environment(\.composerQuestionDestination, questions ? .constant(.questions) : nil)
            .environment(\.dynamicTypeSize, .large)
            .fixedSize(horizontal: false, vertical: true)
        return UIHostingController(rootView: view).sizeThatFits(in: .init(width: width, height: 900)).height
    }

    private func sampleComposer(store: AgentComposerStore,
                                presentation: Binding<AgentComposerKeyboardPresentation>) -> AgentComposerView {
        AgentComposerView(
            store: store, status: .working, hostTelemetry: nil,
            session: .init(model: "Sample model", permissionMode: nil, effort: "medium"),
            sessionControls: .init(isEnabled: true, setModel: { _ in }, setEffort: { _ in }),
            chromeColorScheme: .dark,
            switcher: .init(items: [], selectedID: nil, onSelect: { _ in }, onTogglePin: { _ in }),
            showsAgentSwitcher: false, keyboardHandoff: TerminalKeyboardHandoff(),
            inheritsKeyboardHandoff: false, keyboardHeight: 300,
            actions: .init(canBegin: true, attachLinkCount: 0, addImage: {}, addFile: nil,
                showAttachLinks: {}, openTerminal: nil, isOpeningTerminal: false, showChanges: nil,
                startAgent: nil, manageSnippets: {}, showSkills: nil, showWorktreeDetails: nil,
                renameAgent: nil, renameWorkspace: nil, closeAgent: nil, backToConsole: {}),
            attachLinksPopover: .init(origin: .composerChip, presentedOrigin: .constant(nil), links: [],
                open: { _ in }, copy: { _ in }),
            skills: nil, keyboardPresentation: presentation, prepareKeyboardPresentation: { _ in },
            collapsesWithoutKeyboard: true, floatsOverConversation: true, interrupt: .escape { .sent })
    }

    @Test(arguments: [320, 430, 760])
    func oneLineMessageLeavesRoomForTheConversation(width: Int) {
        for questions in [false, true] {
            let measured = height(width: CGFloat(width), questions: questions)
            // A 36-point picker row, a 44-point action row, and small edge insets.
            #expect(measured >= 80 && measured <= 94)
        }
    }

    @Test func openKeyboardLeavesRoomForTheGrabberAndAMultilineDraft() {
        let resting = height(width: 370)
        let typing = height(width: 370, keyboard: .tools)
        let multiline = height(width: 370, keyboard: .tools, draft: "One\nTwo\nThree")
        #expect(typing > resting + 16)
        #expect(multiline > typing + 20)
    }

    @Test func splitKeyboardDismissesOnlyTheCurrentOwner() {
        let keyboard = SplitComposerKeyboard(), left = UUID(), right = UUID()
        var calls: [UUID] = []
        keyboard.presented(by: left) { calls.append(left) }
        keyboard.presented(by: right) { calls.append(right) }
        keyboard.ended(by: left)
        #expect(keyboard.owner == right)
        keyboard.dismiss()
        keyboard.dismiss()
        #expect(keyboard.owner == nil && calls == [right])
    }

    @Test(arguments: [false, true])
    func bothSplitComposersOfferDismissAndKeepTheirDrafts(stacked: Bool) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.keyWindow
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; previous?.makeKeyAndVisible() }
        let stores = ["First draft", "Second draft"].map { draft in
            let store = AgentComposerStore(target: draft) { _ in throw TransportError.cancelled }
            store.applyEditorDraft(draft, selection: NSRange(location: 0, length: 0))
            return store
        }
        let keyboard = SplitComposerKeyboard()
        let fixture = SplitFixture()
        let layout = stacked ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
        let root = layout {
            ForEach(stores.indices, id: \.self) { i in
                sampleComposer(store: stores[i], presentation: Binding(get: { fixture.presentations[i] },
                    set: { fixture.presentations[i] = $0 }))
                    .frame(minWidth: 0, maxWidth: .infinity)
                    .onPreferenceChange(ComposerDismissButtonFrame.self) { fixture.frames[i] = $0 }
            }
        }
        .environment(\.splitComposerKeyboard, keyboard)
        .environment(\.insideStreamPane, true)
        window.rootViewController = UIHostingController(rootView: root)
        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(200))
        func editors(in view: UIView) -> [AgentComposerUITextView] {
            if let v = view as? AgentComposerUITextView { return [v] }
            return view.subviews.flatMap { editors(in: $0) }
        }
        for i in stores.indices {
            let editor = try #require(editors(in: window).first { $0.text == stores[i].draft })
            let buttonsHidden = fixture.frames.allSatisfy(\.isNull)
            #expect(buttonsHidden)
            #expect(editor.becomeFirstResponder())
            try await waitFor { keyboard.owner != nil && fixture.frames.allSatisfy { $0.width >= 44 && $0.height >= 44 } }
            #expect(editor.isFirstResponder)
            // Both real buttons route here, including the one in the resting row.
            keyboard.dismiss()
            try await waitFor { !editor.isFirstResponder && fixture.frames.allSatisfy(\.isNull) }
            #expect(editors(in: window).allSatisfy { !$0.isFirstResponder })
            #expect(stores.map(\.draft) == ["First draft", "Second draft"])
        }
    }

    private final class SplitFixture {
        var frames = [CGRect.null, CGRect.null]
        var presentations: [AgentComposerKeyboardPresentation] = [.hidden, .hidden]
    }

    private func waitFor(_ condition: () -> Bool) async throws {
        for _ in 0..<75 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(40))
        }
        try #require(condition())
    }
}
