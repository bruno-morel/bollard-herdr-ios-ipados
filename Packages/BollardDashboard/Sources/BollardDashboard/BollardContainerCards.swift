import SwiftUI

/// One card per Compose container in the selected stream.
public struct BollardContainerCards: View {
    let snapshot: BollardContainers
    let host: String?
    let copyAddress: (String) -> Void
    @ScaledMetric(relativeTo: .caption) private var columnWidth: CGFloat = 230

    public init(_ snapshot: BollardContainers, host: String?, copyAddress: @escaping (String) -> Void) {
        self.snapshot = snapshot
        self.host = host
        self.copyAddress = copyAddress
    }

    public var body: some View {
        if snapshot.services.isEmpty {
            Text(snapshot.state == "unprepared" ? "No Docker stack prepared" : "No containers")
        } else {
            let services = snapshot.services
            let counts = Dictionary(grouping: services, by: \.service).mapValues(\.count)
            let running = services.filter { $0.state == "running" }.count
            VStack(alignment: .leading, spacing: 3) {
                Text("\(running)/\(services.count) running")
                    .fontWeight(.semibold).monospacedDigit()
                    .foregroundStyle(running == services.count ? Color.green : .primary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: columnWidth), spacing: 4, alignment: .topLeading)],
                          alignment: .leading, spacing: 3) {
                    ForEach(services.indices, id: \.self) { index in
                        let service = services[index]
                        let title = counts[service.service, default: 0] > 1 ? service.name ?? service.service : service.service ?? service.name
                        ContainerCard(service: service, title: title ?? String(localized: "Container"),
                                      host: host, copyAddress: copyAddress)
                    }
                }
            }
            .modifier(BollardInfoTypography(pointOffset: -1))
        }
    }
}

private struct ContainerCard: View {
    let service: BollardContainers.Service
    let title: String
    let host: String?
    let copyAddress: (String) -> Void
    @Environment(\.bollardInfoDetailFont) private var detailFont
    @ScaledMetric(relativeTo: .caption) private var minimumReadingWidth: CGFloat = 80

    var body: some View {
        let ports = service.endpoints(host: host)
        VStack(alignment: .leading, spacing: 0) {
            if let first = ports.first {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 4) {
                        readings
                            .frame(minWidth: minimumReadingWidth, idealWidth: minimumReadingWidth,
                                   maxWidth: .infinity, alignment: .leading)
                        port(first).fixedSize(horizontal: true, vertical: false)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        readings
                        port(first)
                    }
                }
                ForEach(ports.dropFirst(), id: \.self) { port($0) }
            } else {
                readings
            }
        }
        .padding(.horizontal, 6).padding(.vertical, 1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 6))
        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(.secondary.opacity(0.28)).allowsHitTesting(false) }
        .accessibilityElement(children: .contain)
    }

    private var readings: some View {
        let details = self.details
        return VStack(alignment: .leading, spacing: 1) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    name
                    status
                }
                VStack(alignment: .leading, spacing: 1) {
                    name
                    status
                }
            }
            if !details.isEmpty {
                Text(verbatim: details).font(detailFont).foregroundStyle(.secondary)
            }
        }
    }

    private var name: some View {
        Text(verbatim: title).fontWeight(.semibold)
    }

    private var status: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            if let state = service.state, !state.isEmpty {
                tag(state, color: state == "running" ? .green : .secondary)
            }
            if let health = service.health, !health.isEmpty {
                let color: Color = switch health {
                case "healthy": .green
                case "unhealthy": .red
                default: .orange
                }
                tag(health, color: color)
            }
            if let restarts = service.restarts, restarts > 0 {
                Label("\(restarts)", systemImage: "arrow.clockwise").foregroundStyle(.orange)
                    .accessibilityLabel("\(restarts) restarts")
            }
        }.font(detailFont)
    }

    private func tag(_ value: String, color: Color) -> some View {
        Text(verbatim: value).foregroundStyle(color)
            .padding(.horizontal, 3).background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 3))
    }

    private var details: String {
        var parts: [String] = []
        if let seconds = service.uptimeSeconds, seconds >= 0, service.state == "running" {
            let uptime = Duration.seconds(seconds).formatted(.units(allowed: [.days, .hours, .minutes, .seconds],
                                                                  width: .narrow, maximumUnitCount: 2))
            parts.append(String(localized: "Up \(uptime)"))
        } else if let status = service.status, !status.isEmpty, status != service.state {
            parts.append(status)
        }
        if let memory = service.metrics?.memory, !memory.isEmpty { parts.append(String(localized: "RAM \(memory)")) }
        return parts.joined(separator: " · ")
    }

    private func port(_ endpoint: BollardContainers.Endpoint) -> some View {
        HStack(spacing: 0) {
            if let address = endpoint.address {
                Button { copyAddress(address) } label: {
                    HStack(spacing: 2) {
                        Text(verbatim: endpoint.label).monospacedDigit()
                        Image(systemName: "doc.on.doc")
                    }
                    .padding(.horizontal, 4).padding(.vertical, 2).background(.quaternary, in: .capsule)
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Copy address").accessibilityValue(Text(verbatim: address))
            } else {
                Text(verbatim: endpoint.label).monospacedDigit()
            }
            if let url = endpoint.browserURL {
                Link(destination: url) {
                    Image(systemName: "arrow.up.right.square").frame(width: 44, height: 44).contentShape(Rectangle())
                }.accessibilityLabel("Open in Browser").accessibilityValue(Text(verbatim: url.absoluteString))
            }
        }
        .font(detailFont).buttonStyle(.borderless)
    }
}
