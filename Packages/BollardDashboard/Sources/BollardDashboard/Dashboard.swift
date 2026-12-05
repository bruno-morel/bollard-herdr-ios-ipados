import Foundation

struct DashboardMessage: Identifiable, Equatable {
    let id: Int
    let text: String
    let isReply: Bool
}

struct Stream: Identifiable {
    enum ID { case marketing, work }
    let id: ID
    let title: String
    let branch: String
    var messages: [DashboardMessage]
    var question: String?
    var draft = ""
    var scrollAnchor: Int?

    var canSubmit: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    mutating func submit(connected: Bool) {
        guard connected, canSubmit else { return }
        let reply = DashboardMessage(id: (messages.last?.id ?? 0) + 1, text: draft, isReply: true)
        messages.append(reply)
        scrollAnchor = reply.id
        question = nil
        draft = ""
    }
}

struct Dashboard {
    var connected = true
    var selected: Stream.ID = .work
    var marketing = Stream(
        id: .marketing, title: "Marketing", branch: "launch-copy",
        messages: [
            .init(id: 1, text: "The launch note has two possible openings.", isReply: false)
        ],
        question: "Should the launch note lead with the new feature or the customer story?"
    )
    var work = Stream(
        id: .work, title: "Work", branch: "release-checks",
        messages: [
            "I found the existing release checklist.",
            "The unit checks passed.",
            "The browser check also passed at phone width.",
            "The tablet check passed in landscape.",
            "The keyboard check passed with an external keyboard.",
            "I’ve saved the results in the handoff."
        ].enumerated().map { .init(id: $0.offset + 1, text: $0.element, isReply: false) },
        question: nil
    )
}
