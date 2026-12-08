import Foundation

/// Built from one connected host's live terminals. Parent addresses describe ownership
/// even when two conversations share a checkout or a helper has its own worktree.
public struct BollardConversation {
    public enum Tone { case neutral, ready, attention, failure }

    public struct Member: Identifiable, Hashable {
        public let id: String
        let parent: String?
        public let name: String
        let status: String
        public let kind: String?
        public let title: String
        public let message: String

        public init(id: String, parent: String?, name: String, status: String,
                    kind: String? = nil, title: String = "", message: String = "") {
            self.id = id
            if let parent, !parent.contains("/"), let slash = id.lastIndex(of: "/") {
                self.parent = String(id[...slash]) + parent
            } else {
                self.parent = parent
            }
            self.name = name
            self.status = status
            self.kind = kind
            self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
            self.message = message.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    public let requests: [Member]
    public let tone: Tone

    public init(lead: String?, members: [Member]) {
        self = Inventory(members).conversation(for: lead)
    }

    /// Index one host snapshot once, even when it spans multiple desktop windows.
    public struct Inventory {
        fileprivate let members: [String: Member]
        fileprivate let children: [String?: [Member]]

        public init(_ members: [Member]) {
            self.members = Dictionary(members.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            children = Dictionary(grouping: members, by: \.parent)
        }

        public func conversation(for lead: String?) -> BollardConversation {
            BollardConversation(lead: lead, inventory: self)
        }
    }

    private init(lead: String?, inventory: Inventory) {
        guard let lead, let root = inventory.members[lead] else {
            requests = []
            tone = .neutral
            return
        }
        var family = [root], seen: Set<String> = [lead], index = 0
        while index < family.count {
            for child in inventory.children[family[index].id] ?? [] where seen.insert(child.id).inserted {
                family.append(child)
            }
            index += 1
        }
        requests = family.filter { $0.status == "blocked" }
        if !requests.isEmpty { tone = .attention }
        else if family.contains(where: { ["error", "failed"].contains($0.status) }) { tone = .failure }
        else if ["idle", "done"].contains(root.status) { tone = .ready }
        else { tone = .neutral }
    }
}

/// One expanded stream's pending requests, from inventory and the native answer card.
/// The native reader can identify a question before or after the inventory catches up.
public struct BollardQuestionActivity: Equatable {
    public let requesters: Set<String>
    public let nativeGeneration: Int?

    private let hasNativePanel: Bool
    private let hasCurrentInventory: Bool

    public var hasPendingContent: Bool { !requesters.isEmpty || hasNativePanel || nativeGeneration != nil }

    public init(requesters: Set<String> = [], nativeGeneration: Int? = nil,
                hasNativePanel: Bool = false, hasCurrentInventory: Bool = true) {
        self.requesters = requesters
        self.nativeGeneration = nativeGeneration
        self.hasNativePanel = hasNativePanel
        self.hasCurrentInventory = hasCurrentInventory
    }

    public func tool(after previous: Self, current: StreamTool, inspectingEmptyQuestions: Bool = false) -> StreamTool {
        let newCard = previous.nativeGeneration != nil && nativeGeneration != nil
            && previous.nativeGeneration != nativeGeneration
        if current == .conversation && (newCard || !requesters.isSubset(of: previous.requesters)) {
            return .questions
        }
        if current == .questions && hasCurrentInventory && !hasPendingContent && !inspectingEmptyQuestions {
            return .conversation
        }
        return current
    }
}
