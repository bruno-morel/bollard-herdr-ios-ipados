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
