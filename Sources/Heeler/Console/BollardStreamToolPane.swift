import BollardDashboard
import SwiftUI

/// All reads go through the selected agent's saved host connection. These commands
/// inspect the existing workflow. Opening a pane never starts a job in the terminal.
struct BollardStreamToolPane: View {
    let tool: StreamTool
    let pin: BollardPin
    let row: ConsoleAgent
    let console: ConsoleStore
    @State private var path: String?
    @State private var revision = 0
    @State private var content: Content = .loading

    private struct FileRow: Decodable, Identifiable {
        let path: String
        let status: String
        var id: String { path }
    }
    private struct FileIndex: Decodable { let files: [FileRow]; let truncated: Bool }
    private struct FilePreview: Decodable { let text: String; let truncated: Bool }
    private struct Logs: Decodable { let logs: String; let state: String }
    private enum Content {
        case loading, files(FileIndex), text(String), failure(String)
    }
    private struct ReadKey: Equatable {
        let path: String?
        let revision: Int
        let connection: UInt64?
        let status: String?
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                if path != nil {
                    Button { path = nil } label: { Image(systemName: "chevron.backward") }.accessibilityLabel("Back to files")
                }
                Text(path ?? tool.rawValue).font(.caption.bold()).lineLimit(1)
                Spacer()
                Button { revision += 1 } label: { Image(systemName: "arrow.clockwise") }.accessibilityLabel("Refresh")
            }
            ScrollView {
                switch content {
                case .loading: ProgressView()
                case .text(let text): Text(verbatim: text).font(.caption.monospaced()).textSelection(.enabled)
                case .failure(let text): Text(verbatim: text).foregroundStyle(.secondary)
                case .files(let index):
                    LazyVStack(alignment: .leading) {
                        if index.files.isEmpty { Text("No matching files") }
                        ForEach(index.files) { file in
                            Button { path = file.path } label: {
                                Text(verbatim: [file.status, file.path].filter { !$0.isEmpty }.joined(separator: "  "))
                                    .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                            }
                        }
                        if index.truncated { Text("File list truncated") }
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }.font(.caption).padding(6).background(Color.purple.opacity(0.06))
        .task(id: ReadKey(path: path, revision: revision, connection: console.hostConnectionGenerations[row.hostID],
                          status: tool == .questions ? row.agent.status.rawValue : nil)) {
            content = .loading
            do {
                let result = try await read()
                try Task.checkCancellation()
                content = result
            } catch {
                if !Task.isCancelled { content = .failure(error.localizedDescription) }
            }
        }
    }

    private func read() async throws -> Content {
        if tool == .questions {
            guard row.agent.status == .blocked else { return .text(String(localized: "No pending question reported.")) }
            let report = console.coreProjection(on: row.hostID)?.terminalRecord(at: row.id.paneID)?.status
            if let message = report?.message, !message.isEmpty { return .text(message) }
            let screen = try await console.readAgentScreen(row.id.paneID, on: row.hostID, keepingTo: console.corePin(on: row.hostID))
            return .text(screen.rows.map(\.trimmedText).filter { !$0.isEmpty }.suffix(25).joined(separator: "\n"))
        }
        guard let checkout = pin.checkout, checkout.hasPrefix("/") else {
            return .failure(String(localized: "This agent hasn’t reported a checkout."))
        }
        let browser = [.docs, .files, .git].contains(tool)
        let mode = tool.rawValue.lowercased()
        let command: [String]
        if browser {
            command = ["repo-tui-data.py"] + (path.map { ["--mode", mode, "--", "preview", $0] } ?? [mode])
        } else {
            guard let role = pin.role, ["work", "studio"].contains(role),
                  !pin.name.isEmpty, !pin.name.hasPrefix("-") else {
                return .failure(String(localized: "This tool needs a managed Bollard stream."))
            }
            switch tool {
            case .docker: command = ["work", "observe", pin.name, "--json"]
            case .tests: command = ["work", "tests", "status", pin.name]
            case .review: command = ["work", "review", pin.name, "--status"]
            default: return .text("")
            }
        }
        func quote(_ value: String) -> String { "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'" }
        let script = """
        export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
        cd \(quote(checkout)) || exit 1
        exec "$HOME/.local/bin"/\(command.map(quote).joined(separator: " "))
        """
        let result = try await console.runGitHubSeamScript(Data(script.utf8), on: pin.host)
        if result.exitStatus != 0 {
            let message = String(decoding: result.stderr.isEmpty ? result.stdout : result.stderr, as: UTF8.self)
            return .failure(message.isEmpty ? String(localized: "The host returned an error.") : message)
        }
        let decoder = JSONDecoder()
        if browser {
            if path != nil {
                let preview = try decoder.decode(FilePreview.self, from: result.stdout)
                return .text(preview.text + (preview.truncated ? "\n…" : ""))
            }
            return .files(try decoder.decode(FileIndex.self, from: result.stdout))
        }
        if tool == .docker {
            let logs = try decoder.decode(Logs.self, from: result.stdout)
            return .text(logs.logs.isEmpty ? String(localized: "No recent logs (\(logs.state)).") : logs.logs)
        }
        return .text(String(decoding: result.stdout, as: UTF8.self))
    }
}
