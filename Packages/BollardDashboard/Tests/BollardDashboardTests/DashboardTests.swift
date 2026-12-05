import Testing
@testable import BollardDashboard

@Test func inlineReplyKeepsOtherStreamAndSurvivesDisconnect() {
    var board = Dashboard()
    board.work.scrollAnchor = 3
    board.work.draft = "Keep the tablet result."
    let earlierWork = board.work.messages
    board.selected = .marketing
    board.marketing.draft = "Lead with the story"
    board.connected = false
    board.marketing.submit(connected: board.connected)
    #expect(board.marketing.question != nil)
    #expect(board.marketing.messages.count == 1)
    #expect(board.marketing.draft == "Lead with the story")
    board.connected = true
    #expect(board.marketing.messages.count == 1)
    board.marketing.submit(connected: board.connected)
    board.marketing.submit(connected: board.connected)
    #expect(board.marketing.messages.count == 2)
    #expect(board.marketing.messages.last?.text == "Lead with the story")
    #expect(board.marketing.draft.isEmpty)
    #expect(board.marketing.question == nil)
    #expect(board.work.messages == earlierWork)
    #expect(board.work.scrollAnchor == 3)
    #expect(board.work.draft == "Keep the tablet result.")
}

@Test func emptyAnswerLeavesQuestionPending() {
    var board = Dashboard()
    board.marketing.draft = "   "
    board.marketing.submit(connected: true)
    #expect(board.marketing.question != nil)
    #expect(board.marketing.messages.count == 1)
}
