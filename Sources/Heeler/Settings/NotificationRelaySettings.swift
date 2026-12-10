import Foundation
import Observation

/// The app-side custom Push Relay base URL (#76, ADR 0008). A self-builder who
/// ships their own bundle id and APNs key can point every Host's plugin at
/// their own relay instead of the developer-hosted default; the value is
/// written into each Host's `notify.json` at Notification Registration.
///
/// Empty means "use the production relay"; Notification Registration writes
/// that endpoint to the Host so old plugin configurations converge on the
/// current deployment. Only an http(s) base URL is accepted — a malformed
/// entry yields no `URL`, so a typo never lands on a Host, and the settings
/// screen can flag it instead.
@MainActor
@Observable
final class NotificationRelaySettings {
    private static let defaultsKey = "notification-relay-url"

    var dashboardAlerts: Bool {
        didSet { defaults.set(dashboardAlerts, forKey: "bollard.dashboardAttention") }
    }

    /// The raw text the user typed, persisted verbatim so the field round-trips
    /// (including an in-progress typo the user is still editing).
    var rawValue: String {
        didSet {
            let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                defaults.removeObject(forKey: Self.defaultsKey)
            } else {
                defaults.set(trimmed, forKey: Self.defaultsKey)
            }
        }
    }

    @ObservationIgnored private nonisolated(unsafe) let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        dashboardAlerts = defaults.object(forKey: "bollard.dashboardAttention") as? Bool ?? true
        let stored = defaults.string(forKey: Self.defaultsKey) ?? ""
        if NotificationRelayEndpoint.isLegacyProductionBaseURL(stored) {
            rawValue = ""
            defaults.removeObject(forKey: Self.defaultsKey)
        } else {
            rawValue = stored
        }
    }

    /// A validated custom base URL, or nil when the field is empty or
    /// malformed. Registration resolves nil to the production endpoint.
    var relayURL: URL? {
        Self.validate(rawValue)
    }

    var bollardRelayURL: URL? {
        relayURL.flatMap { Self.isBollardRelay($0) ? $0 : nil }
    }

    nonisolated static func isBollardRelay(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased(), url.user == nil, url.password == nil,
              url.scheme?.lowercased() == "https" || (url.scheme?.lowercased() == "http" && ["127.0.0.1", "localhost", "[::1]"].contains(host)),
              url.query == nil, url.fragment == nil,
              !([NotificationRelayEndpoint.productionBaseURLString] + NotificationRelayEndpoint.legacyProductionBaseURLStrings)
                .contains(where: { URL(string: $0)?.host?.lowercased() == host })
        else { return false }
        return true
    }

    /// Whether the current text is non-empty but not a usable relay URL, so the
    /// settings screen can flag a typo instead of silently ignoring it.
    var hasInvalidEntry: Bool {
        !rawValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && relayURL == nil
    }

    /// HTTP remains available for a relay running on the developer's machine,
    /// but the settings screen must warn before the Host sends a device token
    /// and notification metadata over a cleartext network connection.
    var hasInsecureHTTPEntry: Bool {
        relayURL?.scheme?.lowercased() == "http"
    }

    /// Parses a custom relay base URL: an absolute http(s) URL with a host and
    /// no query or fragment. A path prefix is allowed (the relay may be
    /// deployed under a subpath); the plugin appends `/push` to whatever base
    /// it is given, so a query or fragment would only be a mistake.
    static func validate(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
            let components = URLComponents(string: trimmed),
            let scheme = components.scheme?.lowercased(),
            scheme == "http" || scheme == "https",
            let host = components.host, !host.isEmpty,
            components.query == nil, components.fragment == nil,
            let url = components.url
        else { return nil }
        return url
    }
}
