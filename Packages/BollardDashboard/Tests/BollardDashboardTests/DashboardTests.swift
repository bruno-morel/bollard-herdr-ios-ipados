#if os(macOS)
import AppKit
#endif
import SwiftUI
import Testing
@testable import BollardDashboard

@Test func inlineReplyKeepsOtherStreamAndSurvivesDisconnect() {
    var board = Dashboard()
    board.work.scrollAnchor = 3
    board.work.draft = "Keep the tablet result."
    let earlierWork = board.work.messages
    board.selected = .marketing
    board.marketing.tool = .questions
    board.marketing.draft = "Lead with the story"
    board.connected = false
    board.marketing.submit(connected: board.connected)
    #expect(board.marketing.question != nil)
    #expect(board.marketing.tool == .questions)
    #expect(board.marketing.messages.count == 1)
    #expect(board.marketing.draft == "Lead with the story")
    board.connected = true
    #expect(board.marketing.messages.count == 1)
    board.marketing.submit(connected: board.connected)
    board.marketing.submit(connected: board.connected)
    #expect(board.marketing.messages.count == 2)
    #expect(board.marketing.messages.last?.text == "Lead with the story")
    #expect(board.marketing.draft.isEmpty)
    #expect(board.marketing.question == nil)
    #expect(board.marketing.tool == .conversation)
    #expect(board.work.messages == earlierWork)
    #expect(board.work.scrollAnchor == 3)
    #expect(board.work.draft == "Keep the tablet result.")
}

@Test func emptyAnswerLeavesQuestionPending() {
    var board = Dashboard()
    board.marketing.draft = "   "
    board.marketing.submit(connected: true)
    #expect(board.marketing.question != nil)
    #expect(board.marketing.messages.count == 1)
}

@Test func requestsFollowOnlyLiveDescendantsOfTheSelectedConversation() {
    typealias Member = BollardConversation.Member
    let studio = Member(id: "studio", parent: nil, name: "Studio", status: "done")
    let work = Member(id: "box/work", parent: nil, name: "Work", status: "idle")
    let helper = Member(id: "box/helper", parent: "work", name: "Review", status: "blocked",
                        kind: "permission", message: "Allow this command?")
    let nested = Member(id: "box/nested", parent: "box/helper", name: "Tests", status: "blocked",
                        kind: "question", title: "Which device?", message: "iPhone or iPad?")
    let members = [nested, helper, studio, work]
    let pending = BollardConversation(lead: "box/work", members: members)
    #expect(pending.tone == .attention)
    #expect(pending.requests == [helper, nested])
    #expect(BollardConversation(lead: "studio", members: members).tone == .ready)
    #expect(BollardConversation(lead: "box/work", members: [work, nested]).requests.isEmpty)
    #expect(BollardConversation(lead: "box/work", members: []).tone == .neutral)
}

@Test func aFinishedTurnClearsAnAlertAndWorkingDoesNotAskForInput() {
    for (state, tone): (String, BollardConversation.Tone) in [
        ("blocked", .attention), ("idle", .ready), ("done", .ready),
        ("working", .neutral), ("unknown", .neutral), ("error", .failure),
    ] {
        let agent = BollardConversation.Member(id: "lead", parent: nil, name: "Lead", status: state)
        let value = BollardConversation(lead: agent.id, members: [agent])
        #expect(value.tone == tone)
        #expect(value.requests.isEmpty == (state != "blocked"))
    }
}

@MainActor @Test func accordionFitsShortScreensAndScrollsLongRosters() {
    typealias Accordion = BollardStreamAccordion<String, Text, Text>
    for height: CGFloat in [180, 466, 678, 820, 951] {
        #expect(Accordion.conversationHeight(available: height, count: 1, header: 48) == height - 48)
        let many = Accordion.conversationHeight(available: height, count: 40, header: 48)
        #expect(many >= height * 0.65 && many <= height - 48)
    }
    #expect(Accordion.conversationHeight(available: 678, count: 2, header: 48) == 582)
    #expect(Accordion.conversationHeight(available: 20, count: 2, header: 48) == 0)
}

@MainActor @Test func splitConversationUsesTheBottomCornerBelowTheLastFoldedHeader() {
    typealias Accordion = BollardStreamAccordion<Int, Text, Text>
    let height: CGFloat = 669, header: CGFloat = 44, safeBottom = height - 34
    func inset(_ split: Bool, _ expanded: Int?, _ last: Int, frameBottom: CGFloat = 669) -> CGFloat {
        Accordion.bottomInset(inSplit: split, expanded: expanded, last: last,
                              frameBottom: frameBottom, safeBottom: safeBottom)
    }
    // Left: one folded row before and one after the editor. Right: editor last.
    for (count, expanded, last) in [(3, 1, 2), (1, 0, 0)] {
        let available = height - inset(true, expanded, last)
        let conversation = Accordion.conversationHeight(available: available, count: count, header: header)
        #expect(conversation + CGFloat(count) * header == height)
    }
    #expect(inset(true, nil, 2) == 34) // Footer actions stay inside the safe area.
    #expect(inset(true, nil, 2, frameBottom: height / 2) == 0) // Upper portrait group.
    #expect(inset(false, 1, 2) == 34)
    #expect(inset(false, 2, 2) == 0)
}

@Test func inspectorReadsComposeStatusWithOptionalMetricsAndOnlyPublishedPorts() throws {
    let json = #"""
    {"state":"active","services":[
        {"Service":"web","State":"running","Status":"Up 5 minutes (healthy)",
         "Publishers":[{"PublishedPort":6374,"Protocol":"tcp"},{"PublishedPort":6374,"Protocol":"tcp"},{"TargetPort":80}],
         "Metrics":{"MemUsage":"32MiB / 1GiB"}},
        {"Name":"worker","State":"exited","Publishers":null}
    ]}
    """#
    let result = try JSONDecoder().decode(BollardContainers.self, from: Data(json.utf8))
    #expect(result.services[0].publishedPorts == ":6374")
    #expect(result.services[0].metrics?.memory == "32MiB / 1GiB")
    #expect(result.services[1].publishedPorts.isEmpty)
    #expect(result.services[1].metrics == nil)
    let empty = try JSONDecoder().decode(BollardContainers.self, from: Data(#"{"state":"unprepared","services":[]}"#.utf8))
    #expect(empty.state == "unprepared" && empty.services.isEmpty)
}

@Test func dockerWebLinksUseThePublishedPortAndSelectedHostsAddress() throws {
    let json = #"""
    {"state":"active","services":[{"Service":"web","Publishers":[
        {"URL":"0.0.0.0","TargetPort":5173,"PublishedPort":6873,"Protocol":"tcp"},
        {"URL":"::","TargetPort":5173,"PublishedPort":6873,"Protocol":"tcp"},
        {"URL":"2001:db8::5","TargetPort":9001,"PublishedPort":7443,"AppProtocol":"https"},
        {"URL":"127.0.0.1","TargetPort":8080,"PublishedPort":8081},
        {"URL":"::1","TargetPort":80,"PublishedPort":8082},
        {"TargetPort":80,"PublishedPort":8090,"Protocol":"udp"},
        {"TargetPort":5432,"PublishedPort":7132},
        {"TargetPort":443,"PublishedPort":8443,"app_protocol":"grpc"},
        {"TargetPort":80,"PublishedPort":0},{"TargetPort":80,"PublishedPort":65536}
    ]}]}
    """#
    let snapshot = try JSONDecoder().decode(BollardContainers.self, from: Data(json.utf8))
    let service = try #require(snapshot.services.first)
    let endpoints = service.endpoints(host: "192.168.1.35")
    #expect(endpoints.map(\.label) == [":6873", ":7443", ":8081", ":8082", ":8090/udp", ":7132", ":8443"])
    #expect(endpoints.compactMap { $0.browserURL?.absoluteString } == ["http://192.168.1.35:6873", "https://[2001:db8::5]:7443"])
    #expect(endpoints[5].address == "192.168.1.35:7132")
    #expect(service.endpoints(host: "[2001:db8::8]").first?.browserURL?.absoluteString == "http://[2001:db8::8]:6873")
    #expect(service.endpoints(host: nil).first?.browserURL == nil)
    #expect(service.endpoints(host: "wrong/path").first?.address == nil)
}

@MainActor @Test func statusColumnUsesTheRailOnceOnEitherDisplay() {
    let corner = EdgeInsets(top: 0, leading: 18, bottom: 0, trailing: 18)
    for rail in [EdgeInsets(top: 0, leading: 76, bottom: 0, trailing: 0),
                 EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 76)] {
        let first = StreamRailPadding.margins(rail: rail, corners: corner)
        let next = StreamRailPadding.margins(rail: rail, corners: EdgeInsets())
        #expect(rail.leading > 0 ? first.leading == next.leading : first.trailing == next.trailing)
        #expect(min(first.leading, first.trailing) == 18)
        #expect(StreamRailPadding.margins(rail: EdgeInsets(), corners: corner) == corner)
    }
}

@Test func nativeAnswersAppearOncePerQuestionAndRespectTheSelectedTool() {
    let idle = BollardQuestionActivity()
    let reported = BollardQuestionActivity(requesters: ["lead"])
    let parsed = BollardQuestionActivity(requesters: ["lead"], nativeGeneration: 1)
    let next = BollardQuestionActivity(requesters: ["lead"], nativeGeneration: 2)
    let helper = BollardQuestionActivity(requesters: ["helper"])
    #expect(reported.tool(after: idle, current: .conversation) == .questions)
    #expect(parsed.tool(after: idle, current: .conversation) == .questions)
    // Dismissing a request sticks through the next read of the same dialog.
    #expect(parsed.tool(after: reported, current: .conversation) == .conversation)
    #expect(parsed.tool(after: parsed, current: .conversation) == .conversation)
    #expect(next.tool(after: parsed, current: .conversation) == .questions)
    #expect(helper.tool(after: parsed, current: .conversation) == .questions)
    #expect(helper.tool(after: idle, current: .docs) == .docs)
    #expect(idle.tool(after: helper, current: .questions) == .conversation)
}

@Test func questionsReturnToChatOnlyAfterTheStreamIsClear() {
    let both = BollardQuestionActivity(requesters: ["lead", "helper"], nativeGeneration: 1)
    let helper = BollardQuestionActivity(requesters: ["helper"])
    let reading = BollardQuestionActivity(hasNativePanel: true)
    let offline = BollardQuestionActivity(hasCurrentInventory: false)
    let clear = BollardQuestionActivity()

    #expect(helper.tool(after: both, current: .questions) == .questions)
    #expect(reading.tool(after: helper, current: .questions) == .questions)
    #expect(reading.tool(after: clear, current: .conversation) == .conversation)
    #expect(offline.tool(after: reading, current: .questions) == .questions)
    #expect(clear.tool(after: offline, current: .questions) == .conversation)
    #expect(clear.tool(after: clear, current: .questions) == .conversation)
    #expect(clear.tool(after: clear, current: .questions, inspectingEmptyQuestions: true) == .questions)
    #expect(clear.tool(after: both, current: .tests) == .tests)
}

#if os(macOS)
@MainActor @Test func foldedActionsFitInARowOrStackAndLeaveSmallGapsEmpty() {
    func size(_ width: CGFloat, _ height: CGFloat) -> CGSize {
        let footer = BollardFoldedStreamActions(addStream: {}, settings: {})
        let renderer = ImageRenderer(content: footer)
        renderer.proposedSize = ProposedViewSize(width: width, height: height)
        return renderer.cgImage.map { CGSize(width: $0.width, height: $0.height) } ?? .zero
    }
    let row = size(520, 200)
    #expect(row.width > 150 && row.height >= 44)
    let stack = size(145, 200)
    #expect(stack.width <= 145 && stack.height > row.height)
    #expect(size(520, 24).height <= 1)
    #expect(size(145, 24).height <= 1)
}

@MainActor @Test func fiveDockerCardsFitAnInspectorAndUseExtraWidth() throws {
    let stack = try #require(BollardDashboardView.sampleContainers)
    func height(width: CGFloat, foldedScale: CGFloat = 1) throws -> Int {
        let view = BollardContainerCards(stack, host: "example.invalid", copyAddress: { _ in })
            .environment(\.foldedReadingScale, foldedScale)
            .dynamicTypeSize(.large)
            .frame(width: width)
            .fixedSize(horizontal: false, vertical: true)
        let image = try #require(ImageRenderer(content: view).cgImage)
        #expect(image.width == Int(width))
        return image.height
    }
    let standard = try height(width: 250)
    #expect(standard > 150 && standard <= 260)
    #expect(try height(width: 250, foldedScale: 0.8) <= standard)
    #expect(try height(width: 520) < standard)
    #expect(try height(width: 144) >= standard)
    #expect(stack.services.first?.health == "healthy")
    #expect(stack.services.first?.uptimeSeconds == 7200)
    #expect(stack.services[3].restarts == 1)
}

@MainActor @Test func rotatingTheSplitPlacesTheSameGroupsAcrossTheMidpoint() throws {
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        for stacked in [false, true] {
            let width = stacked ? 670 : 901
            let height = stacked ? 901 : 670
            let view = BollardSplitDeck(stacked: stacked) { side in
                side == .left ? Color.red : Color.blue
            }
            .environment(\.displayScale, 1)
            .environment(\.layoutDirection, direction)
            .frame(width: CGFloat(width), height: CGFloat(height))
            let bitmap = NSBitmapImageRep(cgImage: try #require(ImageRenderer(content: view).cgImage))
            let first = try #require(bitmap.colorAt(x: width / 2 - (stacked ? 0 : 1),
                                                    y: height / 2 - (stacked ? 1 : 0))?.usingColorSpace(.sRGB))
            let second = try #require(bitmap.colorAt(x: width / 2 + (stacked ? 0 : 1),
                                                     y: height / 2 + (stacked ? 1 : 0))?.usingColorSpace(.sRGB))
            #expect(first.redComponent > first.blueComponent)
            #expect(second.blueComponent > second.redComponent)
            #expect(BollardStreamMove(from: .left, stacked: stacked).symbol == (stacked ? "arrow.down" : "arrow.right"))
            #expect(BollardStreamMove(from: .right, stacked: stacked).symbol == (stacked ? "arrow.up" : "arrow.left"))
        }
    }
}

@MainActor @Test func landscapeSplitInfoFitsShortReadingsAndLeavesChatVisibleBelowLongOnes() throws {
    for width in [360, 620] {
        for height in [80, 1200] {
            let view = BollardInspectorLayout(isPresented: true) {
                Color.blue
            } inspector: {
                Color.red.frame(height: CGFloat(height))
            }
            .environment(\.bollardCompactInfo, true)
            .frame(width: CGFloat(width), height: 400)
            let bitmap = NSBitmapImageRep(cgImage: try #require(ImageRenderer(content: view).cgImage))
            let boundary = min(height, 240)
            let panel = try #require(bitmap.colorAt(x: width - 8, y: boundary - 2)?.usingColorSpace(.sRGB))
            let chat = try #require(bitmap.colorAt(x: width - 8, y: boundary + 2)?.usingColorSpace(.sRGB))
            #expect(panel.redComponent > panel.blueComponent)
            #expect(chat.blueComponent > chat.redComponent)
        }
    }
}

@MainActor @Test func infoTextSizeChangesTheReadingAreaIndependently() throws {
    let suite = "bollard-info-test-" + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }

    func textWidth(at points: Int?, scale: CGFloat = 1, detail: Bool = false) throws -> Int {
        defaults.set(points, forKey: BollardInfoTextSize.key)
        struct Sample: View {
            let detail: Bool
            @Environment(\.bollardInfoDetailFont) var detailFont
            var body: some View {
                let label = Text(verbatim: "Container memory and published ports")
                if detail { label.font(detailFont) } else { label }
            }
        }
        let label = Sample(detail: detail)
            .modifier(BollardInfoTypography())
            .environment(\.foldedReadingScale, scale)
            .defaultAppStorage(defaults)
            .fixedSize()
        return try #require(ImageRenderer(content: label).cgImage).width
    }

    let initial = try textWidth(at: nil)
    let minimum = try textWidth(at: BollardInfoTextSize.range.lowerBound)
    let maximum = try textWidth(at: BollardInfoTextSize.range.upperBound)
    #expect(initial == (try textWidth(at: 12)))
    #expect(minimum < initial)
    #expect(initial < maximum)
    for detail in [false, true] {
        let half = try textWidth(at: 8, scale: 0.5, detail: detail)
        let reference = Text(verbatim: "Container memory and published ports").font(.system(size: 4)).fixedSize()
        #expect(half == (try #require(ImageRenderer(content: reference).cgImage).width))
        #expect(try textWidth(at: 8, scale: 0.8, detail: detail) > half)
    }
}

@Test func inspectorResizesRelativeToItsOwnAccordion() {
    func dimension(_ width: CGFloat, fraction: Double) -> InspectorDimension {
        InspectorDimension(extent: width, minimum: 144, maximum: max(144, width - 24),
                           automatic: 280, fraction: fraction)
    }
    let outer = dimension(400, fraction: 0)
    #expect(outer.length(drag: nil) == 280)
    let saved = outer.fraction(after: -40)
    #expect(outer.length(drag: -40) == 240)
    #expect(dimension(800, fraction: saved).length(drag: nil) == 480)
    #expect(outer.length(drag: 1000) == 376)
    #expect(outer.length(drag: -1000) == 144)
    #expect(dimension(100, fraction: saved).length(drag: -20) == 100)
    #expect(dimension(0, fraction: saved).fraction(after: 0) == 0)
}

@MainActor @Test func infoFillsOnlyItsAccordionAtPhoneSplitAndTabletSizes() throws {
    for (width, height) in [(320, 600), (360, 180), (480, 360), (900, 600)] {
        let size = CGSize(width: width, height: height)
        let view = HStack(spacing: 0) {
            Color.green.frame(width: 48)
            VStack(spacing: 0) {
                Color.black.frame(height: 48)
                BollardInspectorLayout(isPresented: true) {
                    Color.blue
                } inspector: {
                    // A fixed-size descendant can draw beyond the frame its parent offers.
                    Color.red.frame(width: size.width * 2, height: size.height * 2)
                        .offset(x: -20, y: -20)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    // Transparent so an inspector underneath the input would still show through.
                    Color.clear.frame(height: 64)
                }
                .background(Color.yellow)
                Color.black.frame(height: 48)
            }.frame(width: size.width)
            Color.green.frame(width: 48)
        }.frame(width: size.width + 96, height: size.height + 96)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        for y in [50, 48 + (height - 64) / 2, 48 + height - 66] {
            let info = try #require(bitmap.colorAt(x: 48 + width - 8, y: y)?.usingColorSpace(.sRGB))
            let chat = try #require(bitmap.colorAt(x: 52, y: y)?.usingColorSpace(.sRGB))
            #expect(info.redComponent > info.blueComponent)
            #expect(chat.blueComponent > chat.redComponent)
            for x in [46, 50 + width] {
                let neighbor = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                #expect(neighbor.greenComponent > neighbor.redComponent)
            }
        }
        for x in [52, 48 + width - 8] {
            for y in [48 + height - 63, 48 + height - 1] {
                let input = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                #expect(input.redComponent > 0.8 && input.greenComponent > 0.8 && input.blueComponent < 0.2)
            }
        }
        for y in [47, 48 + height] {
            let header = try #require(bitmap.colorAt(x: 48 + width - 8, y: y)?.usingColorSpace(.sRGB))
            #expect(header.redComponent < 0.1)
        }
    }
}
#endif
