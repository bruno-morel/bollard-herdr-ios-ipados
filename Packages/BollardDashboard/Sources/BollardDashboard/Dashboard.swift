import Foundation
import Network

struct DashboardMessage: Identifiable, Equatable {
    let id: Int
    let text: String
    let isReply: Bool
}

public enum StreamTool: String, CaseIterable, Sendable {
    case conversation = "Conversation", questions = "Questions", docker = "Docker"
    case docs = "Docs", files = "Files", git = "Git", tests = "Tests", review = "Review"

    public var icon: String {
        switch self {
        case .conversation: "bubble.left"
        case .questions: "questionmark.bubble"
        case .docker: "shippingbox"
        case .docs: "book"
        case .files: "folder"
        case .git: "arrow.triangle.branch"
        case .tests: "testtube.2"
        case .review: "checklist"
        }
    }
}

public enum StreamInfo: String, CaseIterable, Sendable {
    case agent = "Agent", docker = "Containers", git = "Branch"

    public var icon: String {
        switch self {
        case .agent: "person.crop.circle"
        case .docker: "shippingbox"
        case .git: "arrow.triangle.branch"
        }
    }
}

struct Stream: Identifiable {
    enum ID { case marketing, work }
    let id: ID
    let title: String
    let branch: String
    var messages: [DashboardMessage]
    var question: String?
    var tool: StreamTool = .conversation
    var info: StreamInfo = .agent
    var showsInfo: Bool?
    func infoVisible(wide: Bool) -> Bool {
        showsInfo ?? (wide && id == .work)
    }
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
        if question != nil && tool == .questions { tool = .conversation }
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
        question: nil, tool: .tests
    )
}

extension Stream {
    var toolSummary: String {
        switch (tool, id) {
        case (.questions, _): question ?? "All caught up."
        case (.docker, .marketing): "No containers running."
        case (.docker, .work): "web  | Listening on port 3000\nweb  | GET /health 200"
        case (.docs, .marketing): "Launch brief\nLead with one concrete benefit in the opening paragraph."
        case (.docs, .work): "Release checklist\nCheck the phone layout, tablet layout, and keyboard input."
        case (.files, .marketing): "docs/launch-brief.md\ncopy/launch-note.md"
        case (.files, .work): "docs/release-checklist.md\ntests/release-checks.swift"
        case (.git, .marketing): "M  copy/launch-note.md"
        case (.git, .work): "Working tree clean."
        case (.tests, .marketing): "No checks recorded for this stream."
        case (.tests, .work): "✓ Unit checks     ✓ Phone layout\n✓ Tablet layout   ✓ Keyboard input"
        case (.review, .marketing): "Waiting for a decision on the opening paragraph."
        case (.review, .work): "Release checks passed. Independent review pending."
        case (.conversation, _): ""
        }
    }
}

/// Status-only response from work observe for the selected checkout.
public struct BollardContainers: Decodable {
    public let state: String
    public let services: [Service]

    public struct Service: Decodable {
        public let name, service, state, status, health: String?
        public let uptimeSeconds, restarts: Int?
        public let metrics: Metrics?
        private let publishers: [Port]?

        enum CodingKeys: String, CodingKey {
            case name = "Name", service = "Service", state = "State", status = "Status"
            case health = "Health", uptimeSeconds = "UptimeSeconds", restarts = "Restarts"
            case metrics = "Metrics", publishers = "Publishers"
        }

        public var publishedPorts: String {
            Set(endpoints(host: nil).map(\.label)).sorted().joined(separator: ", ")
        }

        public func endpoints(host: String?) -> [Endpoint] {
            var seen = Set<Endpoint>()
            return (publishers ?? []).compactMap { port in
                guard let endpoint = port.endpoint(host: host), seen.insert(endpoint).inserted else { return nil }
                return endpoint
            }
        }

        private struct Port: Decodable {
            let published, target: Int?
            let transport, bind, appProtocol, composeAppProtocol: String?
            enum CodingKeys: String, CodingKey {
                case published = "PublishedPort", target = "TargetPort", transport = "Protocol", bind = "URL"
                case appProtocol = "AppProtocol", composeAppProtocol = "app_protocol"
            }

            func endpoint(host: String?) -> Endpoint? {
                guard let number = published, (1...65535).contains(number) else { return nil }
                let proto = transport?.lowercased() ?? "tcp"
                let binding = (bind ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
                let wildcard = binding.isEmpty || binding == "0.0.0.0" || IPv6Address(binding)?.isAny == true
                let name = (wildcard ? host ?? "" : binding).trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
                let ipv6 = IPv6Address(name)
                let address: String?
                if ipv6 != nil {
                    address = "[\(name)]:\(number)"
                } else if name.range(of: #"^[a-zA-Z0-9._-]+$"#, options: .regularExpression) != nil {
                    address = "\(name):\(number)"
                } else {
                    address = nil
                }
                let loopback = name.lowercased() == "localhost" || name.lowercased().hasSuffix(".localhost")
                    || IPv4Address(name)?.isLoopback == true || ipv6?.isLoopback == true || ipv6?.asIPv4?.isLoopback == true
                let url: URL?
                if proto == "tcp", !loopback, let scheme = webScheme, let address {
                    url = URL(string: "\(scheme)://\(address)", encodingInvalidCharacters: false)
                } else {
                    url = nil
                }
                return Endpoint(label: proto == "tcp" ? ":\(number)" : ":\(number)/\(proto)", address: address, browserURL: url)
            }

            private var webScheme: String? {
                switch (appProtocol ?? composeAppProtocol)?.lowercased() {
                case "http": "http"
                case "https": "https"
                case nil, "":
                    switch target {
                    case 443, 8443: "https"
                    case 80, 8080, 8000, 3000, 5173, 5174, 5175: "http"
                    default: nil
                    }
                default: nil
                }
            }
        }
    }

    public struct Endpoint: Hashable {
        public let label: String
        public let address: String?
        public let browserURL: URL?
    }

    public struct Metrics: Decodable {
        public let memory: String?
        enum CodingKeys: String, CodingKey { case memory = "MemUsage" }
    }
}
