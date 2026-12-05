import SwiftUI

public struct BollardToolsBar: View {
    let tool: StreamTool
    let showsInfo: Bool
    let labels: Bool
    let identity: String
    let select: (StreamTool) -> Void
    let toggleInfo: () -> Void

    public init(tool: StreamTool, showsInfo: Bool, labels: Bool, identity: String,
                select: @escaping (StreamTool) -> Void, toggleInfo: @escaping () -> Void) {
        self.tool = tool
        self.showsInfo = showsInfo
        self.labels = labels
        self.identity = identity
        self.select = select
        self.toggleInfo = toggleInfo
    }

    public var body: some View {
        HStack(spacing: 3) {
            toolMenu([.conversation, .questions], labels)
            Button { select(.docker) } label: {
                chip(.docker, labels: labels, active: tool == .docker)
            }
            .accessibilityLabel("Docker")
            .accessibilityIdentifier("bollard.\(identity).docker")
            toolMenu([.docs, .files, .git], labels)
            toolMenu([.tests, .review], labels)
            Button(action: toggleInfo) {
                Image(systemName: "sidebar.right")
                    .frame(minWidth: 44, minHeight: 44)
                    .foregroundStyle(showsInfo ? Color.accentColor : .secondary)
            }
            .accessibilityLabel(showsInfo ? "Hide stream info" : "Show stream info")
        }
        .font(.caption.weight(.medium))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func toolMenu(_ options: [StreamTool], _ labels: Bool) -> some View {
        let current = tool
        let visible = options.contains(current) ? current : options[0]
        return Menu {
            ForEach(options, id: \.self) { option in
                Button { select(option) } label: {
                    Label(option.rawValue, systemImage: option == current ? "checkmark" : option.icon)
                }
            }
        } label: {
            chip(visible, labels: labels, active: options.contains(current), menu: true)
        }
        .accessibilityLabel(options.map(\.rawValue).joined(separator: ", "))
    }

    private func chip(_ tool: StreamTool, labels: Bool, active: Bool, menu: Bool = false) -> some View {
        HStack(spacing: 4) {
            Image(systemName: tool.icon)
            if labels { Text(verbatim: tool.rawValue) }
            if menu { Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)) }
        }
        .padding(.horizontal, 7)
        .frame(minWidth: 36, minHeight: 28)
        .background(active ? Color.orange.opacity(0.16) : Color.secondary.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 5))
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
    }

}
