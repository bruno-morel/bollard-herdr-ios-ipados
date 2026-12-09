import BollardDashboard
import SwiftUI

@main
struct BollardPreviewApp: App {
    @State private var destination: String?

    var body: some Scene {
        WindowGroup {
            BollardDashboardView(foldedActions: .init(addStream: { destination = "Add stream" },
                                                    settings: { destination = "Settings" }))
                .frame(maxWidth: CommandLine.arguments.contains("-compact-inspector-test") ? 360 : .infinity,
                       maxHeight: CommandLine.arguments.contains("-compact-inspector-test") ? 500 : .infinity)
                .alert(Text(verbatim: destination ?? ""), isPresented: Binding(
                    get: { destination != nil }, set: { if !$0 { destination = nil } }
                )) { Button("Done") { destination = nil } }
        }
    }
}
