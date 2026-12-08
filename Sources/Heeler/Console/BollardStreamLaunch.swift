import Foundation

/// The Git catalog and launch receipt produced by the installed Studio/Work picker.
struct BollardStreamCatalog: Decodable {
    struct Tree: Decodable {
        let path, branch, folder: String
        let stream: String?
        let primary, available: Bool
    }
    struct Ref: Decodable {
        let ref, label: String
        let stream: String?
    }
    struct Role: Decodable {
        let label, description, base: String
    }
    let primary, common, repo, worktree_parent: String
    let `default`: String?
    let current: Tree?
    let trees: [Tree]
    let refs: [Ref]
    let roles: [String: Role]
}

struct BollardStreamSource: Encodable {
    let source, stream, folder: String
    let checkout, ref: String?
}

struct BollardLaunchResult: Decodable {
    let address: String?
    let job: BollardFlowStatus?
}

struct BollardFlowStatus: Decodable {
    let state: String
    let terminal, message, lead, token: String?
    struct Operation: Decodable { let can_retry: Bool }
    let operation: Operation?
}

struct BollardPickerError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

/// Scope every operation to the selected host and core session. All user input
/// is passed as quoted arguments to installed commands, including repository paths.
@MainActor
struct BollardStreamLaunch {
    let host: Host
    let console: ConsoleStore

    func catalog(_ path: String, fetch: Bool = false) async throws -> BollardStreamCatalog {
        try await run("repo-streams.py", [fetch ? "fetch" : "catalog", "--repo", path], long: fetch)
    }

    func open(_ catalog: BollardStreamCatalog, source: BollardStreamSource, role: String,
              agent: String) async throws -> BollardLaunchResult {
        // Use the TUI picker's own live-stream checks, preparation and launch.
        // Keep Python isolated from modules in the user's current directory.
        let driver = """
        import json, os, sys
        sys.path.insert(0, os.path.expanduser('~/.local/bin'))
        try:
            from repo_stream_backend import Backend
            backend = Backend()
            path, common, raw, role, agent = sys.argv[1:]
            catalog = backend.catalog('', path)
            if catalog['common'] != common or role not in catalog['roles']:
                sys.exit('Repository or roles changed. Reload the repository.')
            print(json.dumps(backend.prepare_and_open('', catalog, json.loads(raw), role, agent)))
        except ImportError:
            sys.exit('Install the Bollard workflow tools on this host to create streams.')
        except Exception as error:
            sys.exit(str(error))
        """
        let raw = String(decoding: try JSONEncoder().encode(source), as: UTF8.self)
        return try await run("python3", ["-I", "-c", driver, catalog.primary, catalog.common, raw, role, agent], long: true)
    }

    func status(repo: String, stream: String, base: String) async throws -> BollardFlowStatus {
        try await run(base, ["flow", "status", stream], cwd: repo)
    }

    func retry(repo: String, stream: String, base: String, token: String) async throws -> BollardFlowStatus {
        try await run(base, ["flow", "open", stream, "--retry-token", token], cwd: repo, long: true)
    }

    private func run<T: Decodable>(_ name: String, _ args: [String], cwd: String? = nil, long: Bool = false) async throws -> T {
        guard let projection = console.coreProjection(on: host.id), console.isHostReadyForInput(host.id),
              let core = projection.inventoryCore else {
            throw BollardPickerError(String(localized: "Connect this Herdr Core host first."))
        }
        let quote = HerdrCoreLocator.quoted
        let executable = name == "python3" ? "python3" : #""$HOME/.local/bin"/"# + quote(name)
        let session = HerdrCoreSessionName.normalized(host.sessionName)
        let script = """
        export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
        unset HC_SOCKET
        export HC_SESSION=\(quote(session))
        \(cwd.map { "cd " + quote($0) + " || exit 1" } ?? "")
        exec \(executable) \(args.map(quote).joined(separator: " "))
        """
        let result = try await projection.withHostServices { services in
            guard let ssh = services as? HeelerSSHTransport else {
                throw BollardPickerError(String(localized: "Stream setup needs an SSH connection to the host."))
            }
            return try await ssh.runBoundedScript(Data(script.utf8), feature: "Bollard",
                deadline: .seconds(long ? 300 : 45), remoteSeconds: long ? 290 : 35,
                timeoutMarkerPrefix: "__BOLLARD_PICKER_", timedOut: .hostFileTimedOut)
        }
        guard projection.inventoryCore == core else {
            throw BollardPickerError(String(localized: "The host session changed. Check existing streams before continuing."))
        }
        guard result.exitStatus == 0 else {
            let message = String(decoding: result.stderr.isEmpty ? result.stdout : result.stderr, as: UTF8.self)
            throw BollardPickerError(message.isEmpty ? String(localized: "The host could not complete stream setup.") : message)
        }
        return try JSONDecoder().decode(T.self, from: result.stdout)
    }
}
