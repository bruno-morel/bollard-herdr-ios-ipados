import BollardDashboard
import SwiftUI

/// Each host owns its own draft. Dismissing the sheet never stops a host job.
struct BollardStreamPicker: View {
    let hosts: [Host]
    let pins: [BollardPin]
    let initialPin: BollardPin?
    let console: ConsoleStore
    let split: Bool
    let stacked: Bool
    let open: (BollardPin, BollardSplitStreams.Side?) -> Void
    let manageHosts: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var chosenHost: UUID?
    @State private var existing = true
    @State private var selectionError = ""
    @State private var side: BollardSplitStreams.Side?
    @State private var submitting = false

    private var host: Host? {
        hosts.first { $0.id == chosenHost } ?? hosts.first { $0.id == initialPin?.host } ?? hosts.first
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Stream", selection: $existing) {
                    Text("Existing").tag(true)
                    Text("New").tag(false)
                }.pickerStyle(.segmented).disabled(submitting)
                if hosts.count > 1, let host {
                    Picker("Host", selection: Binding(get: { host.id }, set: { chosenHost = $0 })) {
                        ForEach(hosts) { Text(verbatim: $0.displayName).tag($0.id) }
                    }.disabled(submitting)
                }
                if split {
                    Picker("Open in", selection: $side) {
                        Text("Current arrangement").tag(nil as BollardSplitStreams.Side?)
                        Text(stacked ? "Top half" : "Left column").tag(Optional(BollardSplitStreams.Side.left))
                        Text(stacked ? "Bottom half" : "Right column").tag(Optional(BollardSplitStreams.Side.right))
                    }.disabled(submitting)
                }
                if let host, console.isHostReadyForInput(host.id), !console.hostsAwaitingSnapshot.contains(host.id) {
                    let live = pins.filter { $0.host == host.id }
                    if existing {
                        Section("Running conversations") {
                            if submitting { ProgressView("Checking conversation…") }
                            if !selectionError.isEmpty { Text(verbatim: selectionError).foregroundStyle(.red) }
                            if live.isEmpty { Text("No running conversations on this host.").foregroundStyle(.secondary) }
                            ForEach(live.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }, id: \.self) { pin in
                                Button { select(pin, on: host) } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(verbatim: pin.name).font(.headline)
                                        Text(verbatim: [pin.role, pin.checkout].compactMap { $0 }.joined(separator: " · "))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                }.disabled(submitting)
                            }
                        }
                    } else {
                        BollardNewStream(host: host, pins: live, preferred: initialPin, console: console,
                            submitting: $submitting, open: { open($0, side) })
                            .id(host.id)
                    }
                } else {
                    Text(host == nil ? "Add a Herdr Core host to open streams." : "Connect this host to open streams.")
                    Button("Manage hosts", action: manageHosts)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: chosenHost) { selectionError = "" }
            .navigationTitle("Add stream")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }.disabled(submitting)
            } }
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled(submitting)
    }
    private func select(_ pin: BollardPin, on host: Host) {
        guard !submitting else { return }
        selectionError = ""
        guard let path = pin.checkout, ["studio", "work"].contains(pin.role) else {
            open(pin, side)
            return
        }
        submitting = true
        Task {
            defer { submitting = false }
            do {
                let catalog = try await BollardStreamLaunch(host: host, console: console).catalog(path)
                guard catalog.current?.stream == pin.name,
                      let record = console.coreProjection(on: host.id)?.terminalRecord(at: pin.pane),
                      !record.hasFinished, record.createdMilliseconds == pin.created else {
                    throw BollardPickerError(String(localized: "This conversation changed. Choose its current entry."))
                }
                open(pin, side)
            } catch { selectionError = error.localizedDescription }
        }
    }
}

private struct BollardNewStream: View {
    enum Start: String, CaseIterable { case new, tree, recover }
    let host: Host
    let pins: [BollardPin]
    let preferred: BollardPin?
    let console: ConsoleStore
    @Binding var submitting: Bool
    let open: (BollardPin) -> Void

    @State private var path = ""
    @State private var browser: RemoteDirectoryBrowser?
    @State private var catalog: BollardStreamCatalog?
    @State private var loading = false
    @State private var revision = 0
    @State private var fetch = false
    @State private var start = Start.new
    @State private var ref = ""
    @State private var tree = ""
    @State private var role = "studio"
    @State private var agent = "codex"
    @State private var name = ""
    @State private var folder = ""
    @State private var message = ""
    @State private var error = ""
    @State private var job: String?
    @State private var retryToken: String?
    @State private var target: String?
    @State private var launchCore: String?
    @State private var refreshStatus = 0

    private var service: BollardStreamLaunch { .init(host: host, console: console) }
    private var paths: [String] { Set(pins.compactMap(\.checkout)).sorted() }
    private var repository: String {
        if !path.isEmpty { return path }
        return (preferred?.host == host.id ? preferred?.checkout : nil) ?? paths.first ?? ""
    }
    private var locked: Bool { submitting || job != nil || target != nil }
    private var selectedTree: BollardStreamCatalog.Tree? { catalog?.trees.first { $0.path == tree } }
    private var selectedRef: BollardStreamCatalog.Ref? { catalog?.refs.first { $0.ref == ref } }
    private var stream: String {
        switch start {
        case .new: return name
        case .tree: return selectedTree?.stream ?? ""
        case .recover: return selectedRef?.stream ?? ""
        }
    }
    private var worktreeFolder: String {
        start == .tree ? stream : (folder.isEmpty ? stream : folder)
    }
    private var expectedCheckout: String? {
        guard let catalog else { return nil }
        return catalog.trees.first { $0.stream == stream }?.path ?? catalog.worktree_parent + "/" + worktreeFolder
    }
    private var ready: Bool {
        func slug(_ value: String) -> Bool {
            value.wholeMatch(of: /[a-z0-9]+(?:-[a-z0-9]+)*/) != nil
        }
        return catalog?.roles[role] != nil && slug(stream) && slug(worktreeFolder)
            && (start == .tree ? selectedTree?.available == true : selectedRef != nil)
    }

    var body: some View {
        Group {
            Section("Repository") {
                if !paths.isEmpty {
                    Menu("Recent checkouts") {
                        ForEach(paths, id: \.self) { value in
                            Button(value) { selectRepository(value) }
                        }
                    }
                }
                Button { browse() } label: {
                    Label(catalog?.primary ?? (repository.isEmpty ? String(localized: "Choose repository folder") : repository),
                          systemImage: "folder")
                        .font(.callout).multilineTextAlignment(.leading)
                }
                if loading { ProgressView("Reading repository…") }
                if !loading && (catalog == nil || !error.isEmpty) && !repository.isEmpty {
                    Button("Reload repository") { revision += 1 }
                }
            }.disabled(locked)
            if let catalog {
                sourceFields(catalog).disabled(locked || loading)
                Section("Launch") {
                    Picker("Role", selection: $role) {
                        ForEach(catalog.roles.keys.sorted(), id: \.self) { id in
                            Text(verbatim: catalog.roles[id]?.label ?? id).tag(id)
                        }
                    }
                    if let description = catalog.roles[role]?.description, !description.isEmpty {
                        Text(verbatim: description).font(.caption).foregroundStyle(.secondary)
                    }
                    Picker("Agent", selection: $agent) {
                        Text("Codex").tag("codex")
                        Text("Claude").tag("claude")
                        Text("Cursor").tag("cursor")
                    }
                }.disabled(locked || loading)
                if !locked {
                    Button(start == .new ? "Create stream" : "Open stream") { submit(catalog) }
                        .disabled(!ready || loading)
                }
            }
            if !message.isEmpty { Text(verbatim: message) }
            if !error.isEmpty { Text(verbatim: error).foregroundStyle(.red).textSelection(.enabled) }
            if !submitting, let retryToken, let catalog {
                Button("Retry unfinished setup") { submit(catalog, retry: retryToken) }
            } else if job != nil && !error.isEmpty && !submitting {
                Button("Check setup again") { refreshStatus += 1 }
            }
        }
        .sheet(item: $browser) { model in
            RemoteDirectoryBrowserView(browser: model) { value in
                selectRepository(value)
                browser = nil
            }
        }
        .task(id: CatalogKey(path: repository, revision: revision)) { await load() }
        .task(id: WatchKey(job: job, revision: refreshStatus)) { if let job { await watch(job) } }
        .onChange(of: pins, initial: true) { land() }
        .task(id: target) {
            guard target != nil else { return }
            land()
            do { try await Task.sleep(for: .seconds(20)) } catch { return }
            message = String(localized: "The host opened the stream. Check Existing when its agent appears.")
        }
        .onDisappear { submitting = false }
    }

    private struct CatalogKey: Equatable { let path: String; let revision: Int }
    private struct WatchKey: Equatable { let job: String?; let revision: Int }

    @ViewBuilder private func sourceFields(_ catalog: BollardStreamCatalog) -> some View {
        let trees = catalog.trees.filter { !$0.primary && $0.stream != nil && $0.available }
        let branches = catalog.refs.filter { $0.stream != nil }
        Section("Worktree") {
            Picker("Start from", selection: $start) {
                Text("New worktree").tag(Start.new)
                if !trees.isEmpty { Text("Existing worktree").tag(Start.tree) }
                if !branches.isEmpty { Text("Recover stream branch").tag(Start.recover) }
            }.onChange(of: start) {
                tree = trees.first?.path ?? ""
                ref = start == .recover ? branches.first?.ref ?? "" : catalog.default ?? catalog.refs.first?.ref ?? ""
                folder = ""
            }
            if start == .tree {
                Picker("Worktree", selection: $tree) {
                    ForEach(trees, id: \.path) { Text(verbatim: $0.path).tag($0.path) }
                }
            } else {
                Picker(start == .new ? "Base branch" : "Stream branch", selection: $ref) {
                    ForEach(start == .new ? catalog.refs : branches, id: \.ref) { Text(verbatim: $0.label).tag($0.ref) }
                }
                Button("Fetch remote branches") { fetch = true; revision += 1 }
                if start == .new {
                    TextField("Stream name", text: $name).textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                DisclosureGroup("Worktree folder") {
                    TextField(stream.isEmpty ? String(localized: "Folder name") : stream, text: $folder)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                }
            }
            if let destination = expectedCheckout, !stream.isEmpty {
                Text(verbatim: destination).font(.caption).foregroundStyle(.secondary)
            }
            if start == .new {
                Text("Use lowercase words separated by hyphens.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func browse() {
        browser = RemoteDirectoryBrowser(initialPath: repository, resolveHome: { try await console.remoteHomeDirectory(on: host.id) },
            list: { try await console.listRemoteDirectories(at: $0, on: host.id) })
    }

    private func selectRepository(_ value: String) {
        catalog = nil
        path = value
        fetch = false
        revision += 1
    }

    private func load() async {
        let requested = repository
        guard !requested.isEmpty else { return }
        let fetching = fetch
        fetch = false
        loading = true
        error = ""
        do {
            let data = try await service.catalog(requested, fetch: fetching)
            try Task.checkCancellation()
            if !fetching || catalog?.common != data.common {
                start = .new
                ref = data.default ?? data.refs.first?.ref ?? ""
                role = data.roles["studio"] != nil ? "studio" : data.roles.keys.sorted().first ?? ""
                folder = ""
            } else if !data.refs.contains(where: { $0.ref == ref }) {
                ref = start == .recover ? data.refs.first { $0.stream != nil }?.ref ?? "" : data.default ?? ""
            }
            catalog = data
            // Pin the loaded source even if the list of live agents changes.
            path = requested
        } catch {
            guard !Task.isCancelled else { return }
            catalog = nil
            self.error = error.localizedDescription
        }
        loading = false
    }

    private func submit(_ data: BollardStreamCatalog, retry: String? = nil) {
        guard !submitting, let base = data.roles[role]?.base else { return }
        submitting = true
        error = ""
        message = String(localized: "Preparing stream…")
        retryToken = nil
        launchCore = console.coreProjection(on: host.id)?.inventoryCore
        let source = BollardStreamSource(source: start.rawValue, stream: stream, folder: worktreeFolder,
            checkout: start == .tree ? tree : nil, ref: start == .tree ? nil : ref)
        Task {
            defer { submitting = false }
            do {
                if let retry {
                    job = try await service.retry(repo: data.primary, stream: stream, base: base, token: retry).terminal
                    refreshStatus += 1
                } else {
                    let receipt = try await service.open(data, source: source, role: role, agent: agent)
                    if let address = receipt.address { target = address } else { job = receipt.job?.terminal }
                }
                guard job != nil || target != nil else {
                    throw BollardPickerError(String(localized: "Check Existing for the stream. The host returned no terminal."))
                }
                message = String(localized: "Waiting for the stream…")
            } catch {
                message = ""
                self.error = error.localizedDescription
            }
        }
    }

    private func watch(_ terminal: String) async {
        guard let data = catalog, let base = data.roles[role]?.base else { return }
        error = ""
        do {
            let deadline = ContinuousClock.now + .seconds(120)
            while ContinuousClock.now < deadline {
                try Task.checkCancellation()
                let state = try await service.status(repo: data.primary, stream: stream, base: base)
                try Task.checkCancellation()
                guard state.terminal == nil || state.terminal == terminal else {
                    throw BollardPickerError(String(localized: "Setup changed. Open the conversation from Existing."))
                }
                if state.state == "ready", state.terminal == terminal, let lead = state.lead {
                    target = lead
                    message = String(localized: "Waiting for the agent to appear on this host…")
                    return
                }
                guard ["queued", "preparing"].contains(state.state) else {
                    retryToken = state.operation?.can_retry == true && state.terminal == terminal ? state.token : nil
                    throw BollardPickerError(state.message ?? String(localized: "Stream setup needs attention."))
                }
                message = state.message ?? String(localized: "Preparing stream…")
                try await Task.sleep(for: .seconds(2))
            }
            throw BollardPickerError(String(localized: "Setup is still running. Check again or open it later from Existing."))
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription; message = "" }
        }
    }

    private func land() {
        guard let target, let base = catalog?.roles[role]?.base, let launchCore,
              let pin = pins.first(where: { $0.host == host.id && $0.core == launchCore && $0.pane == target
                  && $0.checkout == expectedCheckout && $0.name == stream && $0.role == base }) else { return }
        open(pin)
    }
}
