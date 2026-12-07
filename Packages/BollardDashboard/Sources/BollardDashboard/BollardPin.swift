import Foundation

/// Scope a saved lane to its host, terminal incarnation and checkout. A recycled
/// terminal address must never silently become the recipient of a draft.
public struct BollardPin: Codable, Hashable, Sendable {
    public let host: UUID
    public let pane: String
    public let core: String?
    public let created: Int?
    public let checkout: String?
    public let name: String
    public let role: String?

    public init(host: UUID, pane: String, core: String?, created: Int?, checkout: String?, name: String, role: String?) {
        self.host = host
        self.pane = pane
        self.core = core
        self.created = created
        self.checkout = checkout
        self.name = name
        self.role = role
    }

    public static func restore(selection: Data?, previousLanes: Data, focus: Int) -> Self? {
        if let selection { return try? JSONDecoder().decode(Self.self, from: selection) }
        guard let lanes = try? JSONDecoder().decode([Self?].self, from: previousLanes) else { return nil }
        if lanes.indices.contains(focus), let focused = lanes[focus] { return focused }
        return lanes.compactMap { $0 }.first
    }

    public func matches(_ other: Self) -> Bool {
        host == other.host && pane == other.pane && core == other.core && created == other.created
            && checkout == other.checkout && role == other.role && (role == nil || name == other.name)
    }
}
