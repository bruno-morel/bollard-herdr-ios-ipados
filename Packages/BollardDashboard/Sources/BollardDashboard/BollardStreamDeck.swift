import SwiftUI

/// Each stream keeps its place when the user expands or folds a conversation.
public struct BollardStreamAccordion<ID: Hashable, Header: View, Detail: View>: View {
    let streams: [ID]
    let expanded: ID?
    let managesToolbarSpace: Bool
    let foldedActions: BollardFoldedStreamActions?
    @Environment(\.bollardSafeBottom) private var safeBottom
    @Environment(\.inBollardSplitDeck) private var inSplit
    @ViewBuilder let header: (ID) -> Header
    @ViewBuilder let detail: (ID) -> Detail
    @ScaledMetric(relativeTo: .subheadline) private var scaledHeaderHeight: CGFloat = 48

    public init(streams: [ID], expanded: ID?, managesToolbarSpace: Bool = true,
                foldedActions: BollardFoldedStreamActions? = nil, @ViewBuilder header: @escaping (ID) -> Header,
                @ViewBuilder detail: @escaping (ID) -> Detail) {
        self.streams = streams
        self.managesToolbarSpace = managesToolbarSpace
        self.foldedActions = foldedActions
        self.expanded = expanded
        self.header = header
        self.detail = detail
    }

    static func conversationHeight(available: CGFloat, count: Int, header: CGFloat) -> CGFloat {
        // A long roster can scroll. Always give the terminal a bounded viewport.
        max(0, min(available - header, max(available * 0.65, available - CGFloat(count) * header)))
    }

    static func bottomInset(inSplit: Bool, expanded: ID?, last: ID?, frameBottom: CGFloat,
                            safeBottom: CGFloat?) -> CGFloat {
        // Each split header protects its own controls at rounded corners.
        // Only the folded shortcuts still need a bottom safe area there.
        guard expanded == nil || (!inSplit && expanded != last), let safeBottom else { return 0 }
        return max(0, frameBottom - safeBottom)
    }

    public var body: some View {
        if managesToolbarSpace {
            accordion.bollardStreamRailLayout()
        } else {
            accordion
        }
    }

    private var accordion: some View {
        GeometryReader { space in
            let height = space.size.height
            let headerHeight = max(44, scaledHeaderHeight)
            let bottomInset = Self.bottomInset(inSplit: inSplit, expanded: expanded, last: streams.last,
                                               frameBottom: space.frame(in: .global).maxY, safeBottom: safeBottom)
            let conversation = Self.conversationHeight(available: max(0, height - bottomInset), count: streams.count, header: headerHeight)
            ScrollViewReader { scroll in
                ScrollView(.vertical) {
                    VStack(spacing: 0) {
                        ForEach(streams, id: \.self) { id in
                            VStack(spacing: 0) {
                                GeometryReader { bounds in
                                    header(id)
                                        .modifier(StreamRailPadding(corners: headerMargins(in: bounds, isSplitHeader: inSplit)))
                                        .frame(maxHeight: .infinity)
                                }
                                .frame(height: headerHeight)
                                .background(.bar)
                                .overlay(alignment: .bottom) { Divider() }
                                if id == expanded {
                                    detail(id)
                                        .frame(width: space.size.width, height: conversation)
                                        .clipped()
                                        .contentShape(.interaction, Rectangle())
                                }
                            }.id(id)
                        }
                        if expanded == nil, let foldedActions {
                            let remaining = max(0, height - bottomInset - CGFloat(streams.count) * headerHeight)
                            if remaining > 0 {
                                foldedActions
                                    .modifier(StreamRailPadding(corners: headerMargins(in: space)))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: remaining)
                            }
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

    private func headerMargins(in bounds: GeometryProxy, isSplitHeader: Bool = false) -> EdgeInsets {
        if #available(iOS 26, macOS 26, *) {
            let corners = bounds.containerCornerInsets
            var margins = EdgeInsets().inset(by: corners, edges: .horizontal)
            if isSplitHeader && corners.bottomLeading.width > 0 {
                // The header label already has a leading gutter. Count it once
                // where its chevron and title meet the lower physical corner.
                margins.leading = max(corners.topLeading.width,
                                      max(0, margins.leading - streamHeaderHorizontalPadding))
            }
            return margins
        }
        return EdgeInsets()
    }
}

/// Fits the two dashboard shortcuts into unused space, without extending the roster.
public struct BollardFoldedStreamActions: View {
    private let addStream: () -> Void
    private let settings: () -> Void

    public init(addStream: @escaping () -> Void, settings: @escaping () -> Void) {
        self.addStream = addStream
        self.settings = settings
    }

    public var body: some View {
        ViewThatFits {
            HStack(spacing: 12) { buttons }.fixedSize().padding(8)
            VStack(spacing: 6) { buttons }.fixedSize(horizontal: false, vertical: true).padding(8)
            Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)
        }
    }

    @ViewBuilder private var buttons: some View {
        Button(action: addStream) {
            Label("Add stream", systemImage: "plus").frame(minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .accessibilityIdentifier("bollard.folded.addStream")
        Button(action: settings) {
            Label("Settings", systemImage: "gearshape").frame(minHeight: 44)
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier("bollard.folded.settings")
    }
}

public extension View {
    @ViewBuilder func bollardStreamRailLayout() -> some View {
        #if os(iOS) && compiler(>=6.4)
        if #available(iOS 27.1, *) {
            modifier(StreamRailLayout())
        } else {
            self
        }
        #else
        self
        #endif
    }
}

public enum BollardStreamMove {
    case left, right, up, down

    public init(from side: BollardSplitStreams.Side, stacked: Bool) {
        if stacked { self = side == .left ? .down : .up }
        else { self = side == .left ? .right : .left }
    }

    public var symbol: String {
        switch self {
        case .left: "arrow.left"
        case .right: "arrow.right"
        case .up: "arrow.up"
        case .down: "arrow.down"
        }
    }

    public func label(for name: String) -> Text {
        switch self {
        case .left: Text("Move \(name) left")
        case .right: Text("Move \(name) right")
        case .up: Text("Move \(name) up")
        case .down: Text("Move \(name) down")
        }
    }
}

/// The two saved groups keep the same view identities as their layout rotates.
public struct BollardSplitDeck<Pane: View>: View {
    let stacked: Bool
    @ViewBuilder let pane: (BollardSplitStreams.Side) -> Pane
    @Environment(\.layoutDirection) private var direction
    @Environment(\.displayScale) private var scale

    public init(stacked: Bool, @ViewBuilder pane: @escaping (BollardSplitStreams.Side) -> Pane) {
        self.stacked = stacked
        self.pane = pane
    }

    public var body: some View {
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        let line = 1 / scale
        layout {
            group(.left, edge: direction == .leftToRight ? .leading : .trailing)
            Rectangle().fill(.separator)
                .frame(width: stacked ? nil : line, height: stacked ? line : nil)
                .accessibilityHidden(true)
            group(.right, edge: direction == .leftToRight ? .trailing : .leading)
        }
        // These are physical left/right assignments, including in right-to-left languages.
        .environment(\.layoutDirection, .leftToRight)
        .environment(\.bollardCompactInfo, !stacked)
        .environment(\.inBollardSplitDeck, true)
        .bollardStreamRailLayout()
    }

    private func group(_ side: BollardSplitStreams.Side, edge: HorizontalEdge) -> some View {
        pane(side)
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .modifier(BollardColumnRail(stacked ? nil : edge))
            .environment(\.layoutDirection, direction)
    }
}

/// Only the column touching a system edge needs its toolbar clearance.
public struct BollardColumnRail: ViewModifier {
    @Environment(\.bollardRailInsets) private var insets
    let edge: HorizontalEdge?

    public init(_ edge: HorizontalEdge?) { self.edge = edge }

    public func body(content: Content) -> some View {
        content.environment(\.bollardRailInsets,
            EdgeInsets(top: 0, leading: edge != .trailing ? insets.leading : 0,
                       bottom: 0, trailing: edge != .leading ? insets.trailing : 0))
    }
}

struct StreamRailPadding: ViewModifier {
    @Environment(\.bollardRailInsets) private var insets
    var enabled = true
    var corners = EdgeInsets()

    func body(content: Content) -> some View {
        content.padding(enabled ? Self.margins(rail: insets, corners: corners) : EdgeInsets())
    }

    static func margins(rail: EdgeInsets, corners: EdgeInsets) -> EdgeInsets {
        // The rail and the rounded corner reserve space from the same edge.
        EdgeInsets(top: 0, leading: max(rail.leading, corners.leading),
                   bottom: 0, trailing: max(rail.trailing, corners.trailing))
    }
}

private extension EnvironmentValues {
    @Entry var inBollardSplitDeck = false
}

public extension EnvironmentValues {
    /// Space reclaimed from the native side toolbar by the expanded conversation.
    @Entry var bollardRailInsets = EdgeInsets()
    @Entry var bollardSafeBottom: CGFloat? = nil
}

#if os(iOS) && compiler(>=6.4)
@available(iOS 27.1, *)
private struct StreamRailLayout: ViewModifier {
    @Environment(\.toolbarVerticalEdge) private var edge

    func body(content: Content) -> some View {
        GeometryReader { safe in
            // With a side toolbar the rows can reach both ends of the display.
            // Extend only into container margins so the keyboard still resizes the stack.
            let edges: Edge.Set = switch edge {
            case .leading: [.vertical, .leading]
            case .trailing: [.vertical, .trailing]
            case nil: []
            }
            content
                .environment(\.bollardSafeBottom, edge != nil ? safe.frame(in: .global).maxY : nil)
                .environment(\.bollardRailInsets, EdgeInsets(
                    top: 0, leading: edge == .leading ? safe.safeAreaInsets.leading : 0,
                    bottom: 0, trailing: edge == .trailing ? safe.safeAreaInsets.trailing : 0))
                .ignoresSafeArea(.container, edges: edges)
        }
    }
}
#endif

private let streamHeaderHorizontalPadding: CGFloat = 10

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
            .lineLimit(1).padding(.horizontal, streamHeaderHorizontalPadding)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(expanded ? Text("Expanded") : Text("Collapsed"))
    }
}
