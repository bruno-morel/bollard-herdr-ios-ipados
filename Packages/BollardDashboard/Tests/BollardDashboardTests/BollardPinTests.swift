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

private func makePin(_ pane: String, host: UUID, created: Int = 14, role: String? = "work") -> BollardPin {
    .init(host: host, pane: pane, core: "instance", created: created, checkout: "/project", name: pane, role: role)
}

@Test func syncReplacesAndPersistsAnEditableSnapshotIncludingAnEmptyOne() throws {
    let host = UUID(), old = makePin("old", host: host), a = makePin("a", host: host), b = makePin("b", host: host)
    var mobile = BollardOpenStreams(pins: [old])
    mobile = BollardDesktopSync.snapshot([(b,"14","14:0:1:1"), (old,nil,nil), (a,"14","14:0:0:0")])
    #expect(mobile.pins == [a,b])
    #expect(mobile.rightGroup == [b])
    mobile.remove(b)
    mobile.add(old)
    mobile.add(old)
    let restored = try JSONDecoder().decode(BollardOpenStreams.self, from: JSONEncoder().encode(mobile))
    #expect(restored.pins == [a,old])
    #expect(restored.visible(live: [old,b,a], readyHosts: [host]) == [a,old])
    #expect(restored.visible(live: [], readyHosts: []) == [a,old])
    #expect(restored.visible(live: [makePin("a", host: host, created: 15)], readyHosts: [host]).isEmpty)
    mobile = BollardDesktopSync.snapshot([])
    #expect(try JSONDecoder().decode(BollardOpenStreams.self, from: JSONEncoder().encode(mobile)).pins.isEmpty)
}

@Test func keepDesktopWindowsTogetherBeforeBalancingMobileSides() {
    let h = UUID(), a = makePin("a", host: h), b = makePin("b", host: h), c = makePin("c", host: h), d = makePin("d", host: h)
    let snapshot = BollardDesktopSync.snapshot([(d,"14","14:1:0:0"),(b,"14","14:0:0:1"),(c,"14","14:0:1:2"),(a,"14","14:0:0:0")])
    #expect(snapshot.pins == [a,b,c,d])
    #expect(snapshot.rightGroup == [d])
    let split = BollardSplitStreams(importing: snapshot.pins, rightGroup: snapshot.rightGroup)
    #expect(split.left == a && split.right == d && split.side(of: c) == .left)
    let nested = BollardDesktopSync.snapshot([(d,"14","14:0:1:3"),(b,"14","14:0:0:1"),(c,"14","14:0:0:2"),(a,"14","14:0:0:0")])
    #expect(nested.rightGroup == [d])
}

@Test func missingPositionHasStableOrderAndRecycledTerminalsStayOut() {
    let h = UUID(), a = makePin("t2", host: h), b = makePin("t10", host: h)
    let pins = BollardDesktopSync.snapshot([(b,"14",nil),(a,"14","15:0:0:0"),(makePin("t1",host:h,created:15),"14",nil),
        (makePin("helper",host:h,role:nil),"14","14:0:0:0")])
    #expect(pins.pins == [a,b] && pins.rightGroup == [b])
}
