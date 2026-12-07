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
        guard let lead, let root = members.first(where: { $0.id == lead }) else {
            requests = []
            tone = .neutral
            return
        }
        let children = Dictionary(grouping: members, by: \.parent)
        var family = [root], seen: Set<String> = [lead], index = 0
        while index < family.count {
            for child in children[family[index].id] ?? [] where seen.insert(child.id).inserted {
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
