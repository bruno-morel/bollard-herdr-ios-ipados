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

    public init(importing pins: [BollardPin], rightGroup: [BollardPin]) {
        rightMembers = rightGroup
        left = pins.first { pin in !rightGroup.contains(where: pin.matches) }
        right = rightGroup.first
        initialized = !rightGroup.isEmpty
    }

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

/// The editable mobile roster. An explicitly empty snapshot stays empty across launches.
public struct BollardOpenStreams: Codable, Equatable {
    public private(set) var pins: [BollardPin]
    public let rightGroup: [BollardPin]
    public init(pins: [BollardPin], rightGroup: [BollardPin] = []) {
        self.pins = pins
        self.rightGroup = rightGroup
    }
    public mutating func add(_ pin: BollardPin) {
        if !pins.contains(where: pin.matches) { pins.append(pin) }
    }
    public mutating func remove(_ pin: BollardPin) {
        pins.removeAll(where: pin.matches)
    }
    public func visible(live: [BollardPin], readyHosts: Set<UUID>) -> [BollardPin] {
        pins.compactMap { old in live.first(where: old.matches) ?? (readyHosts.contains(old.host) ? nil : old) }
    }
}

public enum BollardDesktopSync {
    public static let openLabel = "bollard.desktop-open"
    public static let positionLabel = "bollard.desktop-position"
    public static let requestLabel = "bollard.mobile-open"

    public static func isDesktopOpen(_ pin: BollardPin, stamp: String?) -> Bool {
        guard let created = pin.created, pin.core != nil, pin.checkout != nil,
              ["work", "studio"].contains(pin.role) else { return false }
        return stamp == String(created)
    }

    /// Reduce many desktop windows to at most two mobile groups. Prefer to split between
    /// windows, then between the first desktop split's children, then between lanes.
    public static func snapshot(_ entries: [(pin: BollardPin, stamp: String?, position: String?)]) -> BollardOpenStreams {
        let rows = entries.compactMap { row -> (pin: BollardPin, window: Int, section: Int, order: Int)? in
            guard isDesktopOpen(row.pin, stamp: row.stamp) else { return nil }
            let parts = row.position?.split(separator: ":", omittingEmptySubsequences: false)
            if let parts, parts.count == 4, String(parts[0]) == row.stamp,
               let w = Int(parts[1]), let s = Int(parts[2]), let i = Int(parts[3]), min(w,s,i) >= 0 {
                return (row.pin,w,s,i)
            }
            return (row.pin,.max,.max,.max)
        }.sorted { a,b in
            if a.window != b.window { return a.window < b.window }
            if a.order != b.order { return a.order < b.order }
            if a.pin.host != b.pin.host { return a.pin.host.uuidString < b.pin.host.uuidString }
            return a.pin.pane.localizedStandardCompare(b.pin.pane) == .orderedAscending
        }
        let pins = rows.map(\.pin)
        guard pins.count > 1 else { return .init(pins: pins) }
        let possible = Array(1..<pins.count)
        let windows = possible.filter { rows[$0-1].window != rows[$0].window }
        let sections = possible.filter { rows[$0-1].section != rows[$0].section }
        let cuts = !windows.isEmpty ? windows : (!sections.isEmpty ? sections : possible)
        let cut = cuts.min { abs(pins.count - 2 * $0) < abs(pins.count - 2 * $1) } ?? 1
        return .init(pins: pins, rightGroup: Array(pins[cut...]))
    }
}
