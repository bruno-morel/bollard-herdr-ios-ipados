import Foundation
import Testing
@testable import BollardDashboard

@Test func restoredPinMatchesOnlyTheSameStreamAndTerminal() throws {
    let host = UUID()
    func pin(_ machine: UUID, core: String = "a", created: Int = 15, checkout: String = "/repo/demo",
             role: String = "studio") -> BollardPin {
        .init(host: machine, pane: "t42", core: core, created: created, checkout: checkout, name: "demo", role: role)
    }
    let restored = try JSONDecoder().decode(BollardPin.self, from: JSONEncoder().encode(pin(host)))
    #expect(restored.matches(pin(host)))
    #expect(!restored.matches(pin(UUID())))
    #expect(!restored.matches(pin(host, core: "b")))
    #expect(!restored.matches(pin(host, created: 17)))
    #expect(!restored.matches(pin(host, checkout: "/other/demo")))
    #expect(!restored.matches(pin(host, role: "work")))
}

@Test func restoringTheFoldedDashboardKeepsTheFocusedStream() throws {
    let host = UUID()
    func pin(_ pane: String) -> BollardPin {
        .init(host: host, pane: pane, core: "core", created: 1, checkout: nil, name: pane, role: nil)
    }
    let old = try JSONEncoder().encode([pin("studio"), pin("work")])
    #expect(BollardPin.restore(selection: nil, previousLanes: old, focus: 1) == pin("work"))
    #expect(BollardPin.restore(selection: nil, previousLanes: old, focus: 9) == pin("studio"))
    let current = try JSONEncoder().encode(pin("another window"))
    #expect(BollardPin.restore(selection: current, previousLanes: old, focus: 1) == pin("another window"))
    #expect(BollardPin.restore(selection: Data(), previousLanes: old, focus: 1) == nil)
}

@Test func splitKeepsOneCopyPerAgentAndRemembersBothColumns() throws {
    let host = UUID()
    func pin(_ pane: String, created: Int = 1) -> BollardPin {
        .init(host: host, pane: pane, core: "core", created: created, checkout: nil, name: pane, role: nil)
    }
    let a = pin("a"), b = pin("b"), c = pin("c")
    let all = [a, b, c]
    var split = BollardSplitStreams()
    split.enter(with: [b], focus: b)
    split.seedIfNeeded(with: all, focus: b)
    #expect(split.left == b && split.right == a)
    split.move(c, among: all)
    #expect(split.left == b && split.right == c)
    #expect(all.filter { split.side(of: $0) == .right } == [a, c])
    split.move(b, among: all)
    #expect(split.left == nil && split.right == b)
    split.move(b, among: all)
    #expect(split.left == b && split.right == a)
    split.collapse(.left)
    split.seedIfNeeded(with: all, focus: b)
    #expect(split.left == nil)
    split = try JSONDecoder().decode(BollardSplitStreams.self, from: JSONEncoder().encode(split))
    split.enter(with: all, focus: b)
    #expect(split.left == b && split.right == a)
    #expect(split.side(of: pin("a", created: 2)) == .left)
}

@Test func foldedSplitShowsOneSetOfActionsOnlyWhenBothGroupsAreClosed() {
    let host = UUID()
    let pins = ["one", "two", "three"].map {
        BollardPin(host: host, pane: $0, core: nil, created: nil, checkout: nil, name: $0, role: nil)
    }
    var split = BollardSplitStreams()
    #expect(split.foldedActionsSide(among: []) == nil)
    split.enter(with: pins, focus: pins[0])
    #expect(split.foldedActionsSide(among: pins) == nil)
    split.collapse(.left)
    #expect(split.foldedActionsSide(among: pins) == nil)
    split.collapse(.right)
    #expect(split.foldedActionsSide(among: pins) == .right)
    #expect(split.foldedActionsSide(among: Array(pins.prefix(2))) == .left)
    split.move(pins[2], among: pins)
    split.collapse(.right)
    #expect(split.foldedActionsSide(among: pins) == .left)
    split.open(pins[0])
    #expect(split.foldedActionsSide(among: pins) == nil)
}
