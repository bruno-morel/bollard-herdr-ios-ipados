import BollardDashboard
import SwiftUI

@main
struct BollardPreviewApp: App {
    var body: some Scene {
        WindowGroup {
            BollardDashboardView()
                .frame(maxWidth: CommandLine.arguments.contains("-compact-inspector-test") ? 360 : .infinity,
                       maxHeight: CommandLine.arguments.contains("-compact-inspector-test") ? 500 : .infinity)
        }
    }
}
