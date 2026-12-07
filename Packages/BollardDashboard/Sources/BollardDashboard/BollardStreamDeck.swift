import SwiftUI

/// Each stream keeps its place when the user expands or folds a conversation.
public struct BollardStreamAccordion<ID: Hashable, Header: View, Detail: View>: View {
    let streams: [ID]
    let expanded: ID?
    @ViewBuilder let header: (ID) -> Header
    @ViewBuilder let detail: (ID) -> Detail
    @ScaledMetric(relativeTo: .subheadline) private var headerHeight: CGFloat = 48

    public init(streams: [ID], expanded: ID?, @ViewBuilder header: @escaping (ID) -> Header,
                @ViewBuilder detail: @escaping (ID) -> Detail) {
        self.streams = streams
        self.expanded = expanded
        self.header = header
        self.detail = detail
    }

    static func conversationHeight(available: CGFloat, count: Int, header: CGFloat) -> CGFloat {
        // A long roster can scroll. Always give the terminal a bounded viewport.
        max(0, min(available - header, max(available * 0.65, available - CGFloat(count) * header)))
    }

    public var body: some View {
        #if os(iOS) && compiler(>=6.4)
        if #available(iOS 27.1, *) {
            accordion.modifier(StreamRailLayout())
        } else {
            accordion
        }
        #else
        accordion
        #endif
    }

    private var accordion: some View {
        GeometryReader { space in
            let height = space.size.height
            let conversation = Self.conversationHeight(available: height, count: streams.count, header: headerHeight)
            ScrollViewReader { scroll in
                ScrollView(.vertical) {
                    VStack(spacing: 0) {
                        ForEach(streams, id: \.self) { id in
                            VStack(spacing: 0) {
                                GeometryReader { bounds in
                                    header(id)
                                        .modifier(StreamRailPadding(corners: headerMargins(in: bounds)))
                                        .frame(maxHeight: .infinity)
                                }
                                .frame(height: headerHeight)
                                .background(.bar)
                                .overlay(alignment: .bottom) { Divider() }
                                if id == expanded {
                                    detail(id).frame(height: conversation).clipped()
                                }
                            }.id(id)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .onChange(of: expanded, initial: true) { _, id in
                    if let id, conversation + CGFloat(streams.count) * headerHeight > height {
                        scroll.scrollTo(id, anchor: .top)
                    }
                }
            }
        }
    }

    private func headerMargins(in bounds: GeometryProxy) -> EdgeInsets {
        if #available(iOS 26, macOS 26, *) {
            return EdgeInsets().inset(by: bounds.containerCornerInsets, edges: .horizontal)
        }
        return EdgeInsets()
    }
}

struct StreamRailPadding: ViewModifier {
    @Environment(\.bollardRailInsets) private var insets
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    var enabled = true
    var corners = EdgeInsets()

    func body(content: Content) -> some View {
        #if os(iOS)
        let regularWidth = sizeClass == .regular
        #else
        let regularWidth = false
        #endif
        content.padding(enabled ? Self.margins(rail: insets, corners: corners, regularWidth: regularWidth) : EdgeInsets())
    }

    static func margins(rail: EdgeInsets, corners: EdgeInsets, regularWidth: Bool) -> EdgeInsets {
        // Both clearances start at the same display edge. On the inner display
        // the rail already clears the corner. Keep the compact layout's extra room.
        EdgeInsets(top: 0, leading: regularWidth ? max(rail.leading, corners.leading) : rail.leading + corners.leading,
                   bottom: 0, trailing: regularWidth ? max(rail.trailing, corners.trailing) : rail.trailing + corners.trailing)
    }
}

public extension EnvironmentValues {
    /// Space reclaimed from the native side toolbar by the expanded conversation.
    @Entry var bollardRailInsets = EdgeInsets()
}

#if os(iOS) && compiler(>=6.4)
@available(iOS 27.1, *)
private struct StreamRailLayout: ViewModifier {
    @Environment(\.toolbarVerticalEdge) private var edge

    func body(content: Content) -> some View {
        GeometryReader { safe in
            let edges: Edge.Set = edge == .leading ? .leading : edge == .trailing ? .trailing : []
            content
                .environment(\.bollardRailInsets, EdgeInsets(
                    top: 0, leading: edge == .leading ? safe.safeAreaInsets.leading : 0,
                    bottom: 0, trailing: edge == .trailing ? safe.safeAreaInsets.trailing : 0))
                .ignoresSafeArea(.container, edges: edges)
        }
    }
}
#endif

public struct BollardStreamHeader<Status: View>: View {
    let name: String
    let detail: String
    let expanded: Bool
    let toggle: () -> Void
    @ViewBuilder let status: () -> Status

    public init(name: String, detail: String, expanded: Bool, toggle: @escaping () -> Void,
                @ViewBuilder status: @escaping () -> Status) {
        self.name = name
        self.detail = detail
        self.expanded = expanded
        self.toggle = toggle
        self.status = status
    }

    public var body: some View {
        Button(action: toggle) {
            HStack(spacing: 8) {
                Image(systemName: expanded ? "chevron.down" : "chevron.right")
                    .font(.caption.bold()).frame(width: 16).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: name).font(.subheadline.bold())
                    if !detail.isEmpty { Text(verbatim: detail).font(.caption2).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 2)
                status().font(.caption.weight(.medium)).layoutPriority(1)
            }
            .lineLimit(1).padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(expanded ? Text("Expanded") : Text("Collapsed"))
    }
}
