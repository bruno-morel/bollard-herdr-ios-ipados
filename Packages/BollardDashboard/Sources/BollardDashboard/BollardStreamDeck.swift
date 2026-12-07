import SwiftUI

/// Place the other streams beside the conversation whenever both have room.
public struct BollardStreamDeck<Folded: View, Active: View, Header: View>: View {
    let hasOthers: Bool
    @ViewBuilder let folded: (Bool) -> Folded
    @ViewBuilder let active: (Bool) -> Active
    @ViewBuilder let sidebarHeader: () -> Header

    public init(hasOthers: Bool, @ViewBuilder folded: @escaping (Bool) -> Folded,
                @ViewBuilder active: @escaping (Bool) -> Active,
                @ViewBuilder sidebarHeader: @escaping () -> Header) {
        self.hasOthers = hasOthers
        self.folded = folded
        self.active = active
        self.sidebarHeader = sidebarHeader
    }

    static func railWidth(_ width: CGFloat) -> CGFloat? {
        width >= 600 ? min(248, max(160, width * 0.24)) : nil
    }

    public var body: some View {
        GeometryReader { space in
            let rail = Self.railWidth(space.size.width)
            let sidebar = hasOthers && rail != nil
            let layout = sidebar ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            layout {
                if hasOthers {
                    VStack(spacing: 0) {
                        if sidebar { sidebarHeader() }
                        ScrollView(sidebar ? .vertical : .horizontal) {
                            let stack = sidebar ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                                            : AnyLayout(HStackLayout(spacing: 4))
                            stack { folded(sidebar) }.padding(4)
                        }
                    }
                    .frame(width: rail, height: sidebar ? nil : min(68, max(58, space.size.height * 0.1)))
                    .background(.bar)
                    Rectangle().fill(.separator).frame(width: sidebar ? 1 : nil, height: sidebar ? nil : 1)
                }
                active(sidebar).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(cornerClearance(space))
        }
    }

    // GeometryReader is already inside the ordinary safe area. These are the
    // remaining corner overlaps, including window controls in an iPad window.
    private func cornerClearance(_ space: GeometryProxy) -> EdgeInsets {
        if #available(iOS 26, macOS 26, *) {
            return EdgeInsets().inset(by: space.containerCornerInsets, edges: .vertical)
        }
        return EdgeInsets()
    }
}

public struct BollardFoldedStream<Status: View>: View {
    let name: String
    let detail: String
    let sidebar: Bool
    @ViewBuilder let status: () -> Status

    public init(name: String, detail: String, sidebar: Bool, @ViewBuilder status: @escaping () -> Status) {
        self.name = name
        self.detail = detail
        self.sidebar = sidebar
        self.status = status
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: name).font(.subheadline.bold())
            status().font(.caption.weight(.medium))
            if !detail.isEmpty { Text(verbatim: detail).font(.caption2).foregroundStyle(.secondary) }
        }
        .lineLimit(1).padding(.horizontal, 6)
        .frame(width: sidebar ? nil : 156, alignment: .leading)
        .frame(maxWidth: sidebar ? .infinity : nil, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}
