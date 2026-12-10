import AudioToolbox
import Foundation
import Observation

/// One in-app Agent Notification banner ready to display (#77): where a tap
/// lands and the exact push-renderer copy, so in-app and APNs wording cannot
/// drift.
struct AgentNotificationBanner: Equatable, Sendable {
    let target: AgentNotificationTarget
    let alert: AgentNotificationAlert
    var rexRecipient: RexBannerRecipient? = nil
}

/// A restored session can reuse its block address. Bind a local Rex banner
/// to the answering server, the connection and the foreground that reported.
struct RexBannerRecipient: Equatable, Sendable {
    let instanceID: String
    let connectionGeneration: UInt64
    let followID: UUID
    let pid: Int
    let kind: String

    static func isSupported(on host: Host, kernel: String?) -> Bool {
        host.serverKind == .rex && host.rexSocket?.isWindowsPipe != true &&
            (kernel == HerdrCoreLocator.macOSKernel || kernel == HerdrCoreLocator.linuxKernel)
    }
}

/// Announces foreground Blocked/Error/Done Agent transitions from the Console's
/// live Agent list (#77), replacing system push banners while the app is
/// foregrounded (`willPresent` is always `[]`). Error
/// goes under the Blocked trigger in its own word, and a core
/// Host's Done is already this device's Done in the list.
///
/// The gates mirror the plugin's pipeline, app-side: a transition must hold
/// `holdDuration` before announcing (herdr's status detection flaps), an
/// unchanged request never repeats. Core requests have their own local switch,
/// independent of push consent and the selected stream. Other statuses follow
/// the host’s triggers and presented-agent suppression.
@MainActor
@Observable
final class AgentNotificationBannerStore {
    private(set) var banner: AgentNotificationBanner?

    @ObservationIgnored private var quietEnd = Date.distantPast
    @ObservationIgnored private var wake: Task<Void, Never>?
    @ObservationIgnored private var readingQuestions: Set<UUID> = []
    @ObservationIgnored private let quietInterval: TimeInterval
    @ObservationIgnored private let lastAlertDefaults: UserDefaults?
    @ObservationIgnored private let pushDriven: @MainActor (UUID) -> Bool
    @ObservationIgnored private let claimAudibleSlot: @MainActor () -> Bool
    @ObservationIgnored private let parent: @MainActor (ConsoleAgent.ID) -> ConsoleAgent.ID
    private static let lastKey = "bollard.lastAttentionAlert"
    // One clock for every stream and every dashboard window.
    @ObservationIgnored private var waiting: [AgentNotificationBanner] = []
    @ObservationIgnored private var requests: [ConsoleAgent.ID: CoreRequest] = [:]
    struct CoreRequest: Equatable {
        let kind: String?
        let title: String
        let message: String
    }

    /// Last observed status per pane; a banner candidate is a change of it.
    @ObservationIgnored private var coreIDs: Set<ConsoleAgent.ID> = []
    @ObservationIgnored private var statuses: [ConsoleAgent.ID: AgentStatus] = [:]
    @ObservationIgnored private var rexRecipients: [ConsoleAgent.ID: RexBannerRecipient] = [:]
    @ObservationIgnored private var isForeground = false
    /// In-flight anti-flap holds, cancelled when the status moves on.
    @ObservationIgnored private var holds: [ConsoleAgent.ID: Task<Void, Never>] = [:]
    @ObservationIgnored private var dismissal: Task<Void, Never>?
    @ObservationIgnored private let holdDuration: Duration
    @ObservationIgnored private let dismissDelay: Duration
    @ObservationIgnored private let presentedAgent: @MainActor () -> ConsoleAgent.ID?
    @ObservationIgnored private let triggers:
        @MainActor (Host.ID) -> NotificationTriggerPreferences?
    @ObservationIgnored private let coreAttentionEnabled: @MainActor () -> Bool
    @ObservationIgnored private let playSound: @MainActor () -> Void
    @ObservationIgnored private let rexRecipient: @MainActor (ConsoleAgent.ID) -> RexBannerRecipient?
    @ObservationIgnored private let verifyRexRecipient: @MainActor (ConsoleAgent.ID, RexBannerRecipient) async -> Bool

    /// - Parameters:
    ///   - holdDuration: how long a transition must hold before announcing.
    ///   - dismissDelay: how long a shown banner stays before auto-dismissing.
    ///   - presentedAgent: the Agent currently on screen (the router's
    ///     `path.last`), read at fire time.
    ///   - triggers: the Host's confirmed flags, or the local Rex choice;
    ///     nil means no banner.
    ///   - playSound: the banner's sound; 1007 is the system SMS-alert tone,
    ///     played through the alert route so the ringer switch is honored.
    init(
        holdDuration: Duration = .seconds(3),
        dismissDelay: Duration = .seconds(5),
        quietInterval: TimeInterval = 420,
        lastAlertDefaults: UserDefaults? = nil,
        pushDriven: @escaping @MainActor (UUID) -> Bool = { _ in false },
        claimAudibleSlot: @escaping @MainActor () -> Bool = { true },
        parent: @escaping @MainActor (ConsoleAgent.ID) -> ConsoleAgent.ID = { $0 },
        presentedAgent: @escaping @MainActor () -> ConsoleAgent.ID?,
        triggers: @escaping @MainActor (Host.ID) -> NotificationTriggerPreferences?,
        coreAttentionEnabled: @escaping @MainActor () -> Bool = { true },
        playSound: @escaping @MainActor () -> Void = { AudioServicesPlayAlertSound(1007) },
        rexRecipient: @escaping @MainActor (ConsoleAgent.ID) -> RexBannerRecipient? = { _ in nil },
        verifyRexRecipient: @escaping @MainActor (ConsoleAgent.ID, RexBannerRecipient) async -> Bool = { _, _ in false }
    ) {
        self.quietInterval = quietInterval
        self.lastAlertDefaults = lastAlertDefaults
        self.pushDriven = pushDriven
        self.claimAudibleSlot = claimAudibleSlot
        self.parent = parent
        if let last = lastAlertDefaults?.object(forKey: Self.lastKey) as? Date {
            quietEnd = last.addingTimeInterval(quietInterval)
        }
        self.holdDuration = holdDuration
        self.dismissDelay = dismissDelay
        self.presentedAgent = presentedAgent
        self.triggers = triggers
        self.coreAttentionEnabled = coreAttentionEnabled
        self.playSound = playSound
        self.rexRecipient = rexRecipient
        self.verifyRexRecipient = verifyRexRecipient
    }

    /// The Console feed, same as the router's: diff each pane's status
    /// against the last observed one. A live Core request can already be waiting
    /// on the first snapshot. Other backends use their first snapshot as a baseline.
    func agentsDidChange(_ agents: [ConsoleAgent], coreRequests: [ConsoleAgent.ID: CoreRequest] = [:]) {
        coreIDs = Set(agents.filter { $0.backend == .core }.map(\.id))
        let current = Dictionary(agents.map { ($0.id, $0) }) { _, last in last }
        for id in statuses.keys where current[id] == nil {
            forget(id)
        }
        for (id, agent) in current {
            if agent.backend == .rex {
                guard isForeground, triggers(id.hostID) != nil, let recipient = rexRecipient(id) else {
                    forget(id)
                    continue
                }
                if rexRecipients[id] != recipient {
                    forget(id)
                    rexRecipients[id] = recipient
                }
            } else if rexRecipients[id] != nil {
                forget(id)
            }
            let previous = statuses[id]
            let status = agent.agent.status
            let request = status == .blocked ? coreRequests[id] : nil
            let previousRequest = requests[id]
            requests[id] = request
            let replacement = previousRequest != nil && request != nil && previousRequest != request
            guard status != previous || replacement else { continue }
            statuses[id] = status
            cancelHold(for: id)
            removeBanner(for: id)
            let pendingOnArrival = agent.backend == .core && status == .blocked
            guard previous != nil || pendingOnArrival, status == .blocked || status == .error || status == .done else {
                continue
            }
            if agent.backend == .rex, status == .done, triggers(id.hostID)?.done != true { continue }
            scheduleHold(for: agent, status: status)
        }
    }

    func setRexForeground(_ active: Bool, agents: [ConsoleAgent]) {
        guard isForeground != active else { return }
        isForeground = active
        if !active { waiting.removeAll() }
        for id in rexRecipients.keys { forget(id) }
        if active {
            agentsDidChange(agents, coreRequests: requests)
        } else {
            // Never drain a queue or play its next sound after leaving the dashboard.
            waiting.removeAll()
            wake?.cancel(); wake = nil
            dismiss()
            for id in holds.keys { cancelHold(for: id) }
        }
    }

    func rexPreferencesDidChange(for hostID: Host.ID, agents: [ConsoleAgent]) {
        for id in rexRecipients.keys where id.hostID == hostID { forget(id) }
        agentsDidChange(agents)
    }

    private func forget(_ id: ConsoleAgent.ID) {
        statuses[id] = nil
        requests[id] = nil
        rexRecipients[id] = nil
        cancelHold(for: id)
        removeBanner(for: id)
    }

    private func removeBanner(for id: ConsoleAgent.ID) {
        waiting.removeAll { $0.target.agentID == id }
        if banner?.target.agentID == id { dismiss() }
    }

    /// A Rex block can change hands while a banner is visible. Re-read its
    /// foreground before handing its ordinary Host and pane address to the router.
    func open(_ tapped: AgentNotificationBanner, route: @MainActor (AgentNotificationTarget) -> Void) async {
        guard banner == tapped else { return }
        if let recipient = tapped.rexRecipient {
            let id = tapped.target.agentID
            let verified = await verifyRexRecipient(id, recipient)
            guard banner == tapped else { return }
            guard verified, isForeground, triggers(id.hostID) != nil, rexRecipient(id) == recipient else {
                dismiss()
                return
            }
        }
        dismiss()
        route(tapped.target)
    }

    func dismiss() {
        dismissal?.cancel()
        dismissal = nil
        banner = nil

    }

    private func scheduleHold(for agent: ConsoleAgent, status: AgentStatus) {
        let hold = holdDuration
        holds[agent.id] = Task { [weak self] in
            try? await Task.sleep(for: hold)
            guard !Task.isCancelled else { return }
            self?.holds[agent.id] = nil
            self?.present(agent, status: status)
        }
    }

    private func cancelHold(for id: ConsoleAgent.ID) {
        holds[id]?.cancel()
        holds[id] = nil
    }

    /// The held transition fires: apply the presentation-time gates, then
    /// show the banner with the push renderer's exact copy.
    private func present(_ agent: ConsoleAgent, status: AgentStatus) {
        let recipient = rexRecipients[agent.id]
        if agent.backend == .rex {
            guard isForeground, let recipient, rexRecipient(agent.id) == recipient else { return }
        }
        let target = AgentNotificationTarget(hostID: agent.hostID, paneID: agent.agent.paneID)
        let coreRequest = agent.backend == .core && status == .blocked
        if coreRequest {
            guard isForeground, coreAttentionEnabled() else { return }
        } else {
            guard !AgentNotificationRouting.shouldSuppressBanner(target: target, presentedAgent: presentedAgent()),
                  let notify = triggers(agent.hostID), status == .done ? notify.done : notify.blocked else { return }
        }
        let next = AgentNotificationBanner(
            target: target,
            alert: AgentNotificationRenderer.alert(
                workspace: coreRequest ? (agent.paneLabel ?? agent.workspaceLabel) : agent.workspaceLabel,
                agentKind: agent.agent.kind, status: status),
            rexRecipient: recipient)
        // Registered JumpBox streams have one delivery authority in both app states.
        if pushDriven(agent.hostID) { return }
        guard status != .done || agent.backend != .core, readingQuestions.isEmpty else { return }
        waiting.append(next)
        flush()
    }

    func questionsVisible(_ visible: Bool, in scene: UUID) {
        if visible {
            readingQuestions.insert(scene)
            waiting.removeAll()
            wake?.cancel(); wake = nil
            dismiss()
        } else { readingQuestions.remove(scene) }
    }

    // iOS already routes this same push to the lock screen when backgrounded.
    func receivedBatch(_ target: AgentNotificationTarget, alert: AgentNotificationAlert) {
        guard isForeground, coreAttentionEnabled(), readingQuestions.isEmpty else { return }
        guard quietEnd <= Date() else { return }
        waiting.removeAll()
        show(.init(target: target, alert: alert))
    }

    private func flush() {
        guard !waiting.isEmpty, readingQuestions.isEmpty else { return }
        let remaining = quietEnd.timeIntervalSinceNow
        if remaining > 0 {
            if wake == nil {
                wake = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(remaining))
                    guard !Task.isCancelled else { return }
                    self?.wake = nil
                    self?.flush()
                }
            }
            return
        }
        var next = waiting.removeFirst()
        let all = statuses.filter { $0.value == .blocked && !pushDriven($0.key.hostID) &&
            (triggers($0.key.hostID)?.blocked == true || (coreIDs.contains($0.key) && coreAttentionEnabled())) }
        if !all.isEmpty, all[next.target.agentID] != nil {
            let count = Set(all.keys.map { parent($0) }).count
            let root = parent(next.target.agentID)
            let target = AgentNotificationTarget(hostID: root.hostID, paneID: root.paneID,
                opensQuestions: coreIDs.contains(next.target.agentID), opensInbox: count > 1)
            next = .init(target: target, alert: all.count > 1 ? AgentNotificationRenderer.summary(questions: all.count, streams: count) : next.alert,
                         rexRecipient: next.rexRecipient)
        }
        waiting.removeAll()
        guard claimAudibleSlot() else { return }
        show(next)
    }

    private func show(_ next: AgentNotificationBanner) {
        let now = Date()
        quietEnd = now.addingTimeInterval(quietInterval)
        lastAlertDefaults?.set(now, forKey: Self.lastKey)
        banner = next
        playSound()
        armDismissal()
    }

    private func armDismissal() {
        dismissal?.cancel()
        let delay = dismissDelay
        dismissal = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }
}
