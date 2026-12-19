import AppKit
import Foundation

enum OpenClawState: String {
    case notInstalled, stopped, starting, ready
}

enum OpenClawClient {
    static let home = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".openclaw")
    static var configURL: URL { home.appendingPathComponent("openclaw.json") }

    static var cliPath: String? {
        let fm = FileManager.default
        var candidates = [
            "/opt/homebrew/bin/openclaw", "/usr/local/bin/openclaw",
            NSHomeDirectory() + "/.openclaw/bin/openclaw", NSHomeDirectory() + "/.local/bin/openclaw",
            NSHomeDirectory() + "/.npm-global/bin/openclaw", NSHomeDirectory() + "/.volta/bin/openclaw",
            NSHomeDirectory() + "/.bun/bin/openclaw",
        ]
        let nvm = NSHomeDirectory() + "/.nvm/versions/node"
        if let versions = try? fm.contentsOfDirectory(atPath: nvm) {
            candidates += versions.sorted(by: >).map { "\(nvm)/\($0)/bin/openclaw" }
        }
        return candidates.first { fm.isExecutableFile(atPath: $0) }
    }

    private static func config() -> [String: Any]? {
        guard let data = try? Data(contentsOf: configURL) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private static var gateway: (port: Int, token: String?) {
        let g = config()?["gateway"] as? [String: Any]
        let auth = g?["auth"] as? [String: Any]
        return (g?["port"] as? Int ?? 18789, auth?["token"] as? String ?? auth?["password"] as? String)
    }

    private static func request(_ path: String) -> URLRequest {
        var r = URLRequest(url: URL(string: "http://127.0.0.1:\(gateway.port)/\(path)")!)
        if let token = gateway.token { r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return r
    }

    static func status() async -> OpenClawState {
        guard cliPath != nil, FileManager.default.fileExists(atPath: configURL.path) else { return .notInstalled }
        var r = request("v1/models")
        r.timeoutInterval = 2
        guard let (_, response) = try? await URLSession.shared.data(for: r),
              let code = (response as? HTTPURLResponse)?.statusCode else { return .stopped }

        if code == 404 { tune() }
        return code == 200 ? .ready : .starting
    }

    static func start() {
        guard let cli = cliPath else { return }
        tune()
        let dir = (cli as NSString).deletingLastPathComponent
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "nohup '\(cli)' gateway run >/dev/null 2>&1 &"]
        process.environment = ["PATH": "\(dir):/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin", "HOME": NSHomeDirectory()]
        try? process.run()
        DebugLog.log("OpenClaw gateway starting")
    }

    static func runSetupInTerminal() {
        guard let source = Bundle.main.url(forResource: "openclaw-setup", withExtension: "sh"),
              let body = try? String(contentsOf: source, encoding: .utf8) else { return }
        let script = AppPaths.support.appendingPathComponent("openclaw-setup.command")
        let header = "#!/bin/bash\nexport AGENT_MODEL='\(ModelCatalog.agent)'\nexport CONTEXT='\(ModelCatalog.context)'\n"
        try? (header + body).write(to: script, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        NSWorkspace.shared.open(script)
    }

    static func tune() {
        guard var c = config() else { return }
        var gateway = c["gateway"] as? [String: Any] ?? [:]
        var http = gateway["http"] as? [String: Any] ?? [:]
        var endpoints = http["endpoints"] as? [String: Any] ?? [:]
        endpoints["chatCompletions"] = ["enabled": true]
        http["endpoints"] = endpoints
        gateway["http"] = http
        c["gateway"] = gateway

        let tools = c["tools"] as? [String: Any] ?? [:]
        if tools["profile"] == nil || tools["profile"] as? String == "full" {
            c["tools"] = ["profile": "minimal", "alsoAllow": ["exec", "web_fetch"]]
        }

        var agents = c["agents"] as? [String: Any] ?? [:]
        var defaults = agents["defaults"] as? [String: Any] ?? [:]
        defaults["model"] = ["primary": "ollama/\(ModelCatalog.agent)"]
        agents["defaults"] = defaults
        c["agents"] = agents

        var models = c["models"] as? [String: Any] ?? [:]
        var providers = models["providers"] as? [String: Any] ?? [:]
        var ollama = providers["ollama"] as? [String: Any] ?? [:]
        ollama["baseUrl"] = "http://127.0.0.1:11434"
        ollama["api"] = "ollama"
        ollama["apiKey"] = ollama["apiKey"] ?? "ollama-local"
        var list = ollama["models"] as? [[String: Any]] ?? []
        if !list.contains(where: { $0["id"] as? String == ModelCatalog.agent }) {
            list.append(["id": ModelCatalog.agent, "name": ModelCatalog.agent])
        }
        list = list.map { m in
            guard m["id"] as? String == ModelCatalog.agent else { return m }
            var m = m
            m["contextTokens"] = ModelCatalog.context
            var params = m["params"] as? [String: Any] ?? [:]
            params["num_ctx"] = ModelCatalog.context
            m["params"] = params
            return m
        }
        ollama["models"] = list
        providers["ollama"] = ollama
        models["providers"] = providers
        c["models"] = models

        if let data = try? JSONSerialization.data(withJSONObject: c, options: [.prettyPrinted, .sortedKeys]),
           data != (try? Data(contentsOf: configURL)) {
            try? data.write(to: configURL, options: .atomic)
        }
        writeBrief()
    }

    private static func writeBrief() {
        let workspace = home.appendingPathComponent("workspace")
        guard FileManager.default.fileExists(atPath: workspace.path) else { return }
        let brief = """
        # Working for Atlas AI

        You carry out tasks on this Mac for Atlas AI. Use the `exec` tool with macOS commands.

        - Open an app: `open -a "App Name"`. Quit one: `osascript -e 'quit app "App Name"'`.
        - Work inside apps with AppleScript through `osascript`: Music, Safari, Finder, Notes, Mail, Calendar, Reminders, Messages, and System Events for clicks and keystrokes.
        - Open a website: `open "https://example.com"`.
        - Files: prefer `trash` over `rm`.
        - Ask first before deleting anything, sending a message or email, or spending money.

        Finish with one or two plain sentences saying what you did.
        """
        let agents = workspace.appendingPathComponent("AGENTS.md")
        if (try? String(contentsOf: agents, encoding: .utf8)) != brief {
            try? brief.write(to: agents, atomically: true, encoding: .utf8)
        }
        try? FileManager.default.removeItem(at: workspace.appendingPathComponent("BOOTSTRAP.md"))
    }

    static func run(_ text: String, session: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                var r = request("v1/chat/completions")
                r.httpMethod = "POST"
                r.timeoutInterval = 900
                r.setValue("application/json", forHTTPHeaderField: "Content-Type")
                r.httpBody = try? JSONSerialization.data(withJSONObject: [
                    "model": "openclaw/default", "stream": true, "user": session,
                    "messages": [["role": "user", "content": text]],
                ] as [String: Any])
                do {
                    let (bytes, response) = try await URLSession.shared.bytes(for: r)
                    guard let http = response as? HTTPURLResponse else { throw OllamaError.unreachable }
                    guard http.statusCode == 200 else { throw OllamaError.badResponse(http.statusCode) }
                    for try await line in bytes.lines {
                        guard line.hasPrefix("data:") else { continue }
                        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        if payload == "[DONE]" { break }
                        guard let obj = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any],
                              let choice = (obj["choices"] as? [[String: Any]])?.first,
                              let delta = choice["delta"] as? [String: Any],
                              let piece = delta["content"] as? String else { continue }
                        continuation.yield(piece)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
