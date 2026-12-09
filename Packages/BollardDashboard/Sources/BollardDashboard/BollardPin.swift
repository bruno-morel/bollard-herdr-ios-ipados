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

/// A scene's split arrangement. Membership follows the terminal incarnation
/// so a reused address cannot inherit a previous stream's open conversation.
public struct BollardSplitStreams: Codable, Equatable {
    public enum Side: String, Codable { case left, right }
    private var rightMembers: [BollardPin] = []
    public private(set) var left: BollardPin?
    public private(set) var right: BollardPin?
    private var initialized = false

    public init() {}

    public func side(of pin: BollardPin) -> Side {
        rightMembers.contains(where: pin.matches) ? .right : .left
    }

    public func expanded(on side: Side) -> BollardPin? { side == .left ? left : right }

    /// Both actions belong to the dashboard. Show one pair in the group with more
    /// unused space, including an empty group. Ties use the left (top in portrait).
    public func foldedActionsSide(among pins: [BollardPin]) -> Side? {
        guard left == nil, right == nil, !pins.isEmpty else { return nil }
        let rightCount = pins.filter { side(of: $0) == .right }.count
        return rightCount < pins.count - rightCount ? .right : .left
    }

    public mutating func open(_ pin: BollardPin) {
        if side(of: pin) == .left { left = pin } else { right = pin }
    }

    public mutating func collapse(_ side: Side) {
        if side == .left { left = nil } else { right = nil }
    }

    public mutating func seedIfNeeded(with pins: [BollardPin], focus: BollardPin?) {
        if !initialized { enter(with: pins, focus: focus) }
    }

    public mutating func enter(with pins: [BollardPin], focus: BollardPin?) {
        guard let current = focus ?? pins.first else { return }
        if !initialized {
            guard let other = pins.first(where: { !current.matches($0) }) else {
                open(current)
                return
            }
            rightMembers = [other]
            right = other
            initialized = true
        }
        open(current)
    }

    public mutating func move(_ pin: BollardPin, among pins: [BollardPin]) {
        initialized = true
        let source = side(of: pin)
        let wasOpen = expanded(on: source)?.matches(pin) == true
        if source == .left { rightMembers.append(pin) }
        else { rightMembers.removeAll(where: pin.matches) }
        if wasOpen {
            collapse(source)
            if let replacement = pins.first(where: { side(of: $0) == source }) { open(replacement) }
        }
        open(pin)
    }
}
