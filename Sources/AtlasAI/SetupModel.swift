import AppKit
import Foundation

enum OllamaState { case checking, running, notRunning, notInstalled }

@MainActor
final class SetupModel: ObservableObject {
    @Published var ollama: OllamaState = .checking
    @Published var textInstalled = false
    @Published var visionInstalled = false
    @Published var agentInstalled = false
    @Published var openclaw: OpenClawState = .notInstalled

    @Published var onCPU = false
    @Published var progress: [String: Double] = [:]
    @Published var pullStatus: [String: String] = [:]
    @Published var pullError: String?
    @Published var voice: PermissionState = Permissions.voice
    @Published var screen: PermissionState = Permissions.screen

    private var pulls: [String: Task<Void, Never>] = [:]
    private var monitor: Task<Void, Never>?

    var engineReady: Bool { ollama == .running && textInstalled }
    var isPulling: Bool { !pulls.isEmpty }

    static var ollamaAppURL: URL? {
        let candidates = ["/Applications/Ollama.app", NSHomeDirectory() + "/Applications/Ollama.app"]
        return candidates.first(where: { FileManager.default.fileExists(atPath: $0) }).map { URL(fileURLWithPath: $0) }
    }

    static var ollamaCLIPath: String? {
        ["/opt/homebrew/bin/ollama", "/usr/local/bin/ollama"].first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    func refresh() async {
        voice = Permissions.voice
        screen = Permissions.screen

        if let models = await OllamaClient.installedModels() {
            misses = 0
            ollama = .running
            textInstalled = OllamaClient.hasModel(ModelCatalog.text, in: models)
            visionInstalled = OllamaClient.hasModel(ModelCatalog.vision, in: models)
            agentInstalled = OllamaClient.hasModel(ModelCatalog.agent, in: models)
            onCPU = await OllamaClient.runningOnCPU()
        } else {
            misses += 1
            if misses < 2, ollama != .notInstalled {
                if ollama != .running { ollama = .checking }
                await refreshAgent()
                return
            }
            textInstalled = false
            visionInstalled = false
            agentInstalled = false
            onCPU = false
            ollama = (Self.ollamaAppURL != nil || Self.ollamaCLIPath != nil) ? .notRunning : .notInstalled
        }
        await refreshAgent()
    }

    private var gatewayStartedAt: Date?
    private var misses = 0

    private func refreshAgent() async {
        var state = await OpenClawClient.status()
        if state == .stopped, ollama == .running, agentInstalled {
            if gatewayStartedAt.map({ Date().timeIntervalSince($0) > 60 }) ?? true {
                gatewayStartedAt = Date()
                OpenClawClient.start()
            }
            state = .starting
        }
        if state == .ready { gatewayStartedAt = nil }
        if openclaw != state { openclaw = state }
    }

    func setUpOpenClaw() {
        OpenClawClient.runSetupInTerminal()
    }

    func restartOllama() {
        let brew = ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].first { FileManager.default.isExecutableFile(atPath: $0) }
        let agents = NSHomeDirectory() + "/Library/LaunchAgents/"
        let usesBrewService = brew != nil && ["homebrew.mxcl.ollama.plist", "sh.brew.ollama.plist"]
            .contains { FileManager.default.fileExists(atPath: agents + $0) }
        if let brew, usesBrewService {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: brew)
            p.arguments = ["services", "restart", "ollama"]
            try? p.run()
        } else {
            NSWorkspace.shared.runningApplications.filter { $0.bundleIdentifier == "com.electron.ollama" || $0.localizedName == "Ollama" }.forEach { $0.terminate() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.startOllama() }
        }
        onCPU = false
        Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            await OllamaClient.preload(model: ModelCatalog.text)
            await refresh()
        }
    }

    func startMonitoring(interval: TimeInterval = 6) {
        monitor?.cancel()
        monitor = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            }
        }
    }

    func startOllama() {
        if let app = Self.ollamaAppURL {
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        } else if let cli = Self.ollamaCLIPath {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: cli)
            process.arguments = ["serve"]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try? process.run()
        }
        Task {
            for _ in 0..<10 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                await refresh()
                if ollama == .running { break }
            }
        }
    }

    func openOllamaDownload() {
        if let url = URL(string: "https://ollama.com/download") { NSWorkspace.shared.open(url) }
    }

    func pull(_ model: String) {
        guard pulls[model] == nil, ollama == .running else { return }
        pullError = nil
        progress[model] = 0
        pullStatus[model] = "Starting"
        pulls[model] = Task { [weak self] in
            var layers: [String: (total: Int64, done: Int64)] = [:]
            do {
                for try await p in OllamaClient.pull(model: model) {
                    guard let self else { return }
                    if let digest = p.digest, let total = p.total {
                        layers[digest] = (total, p.completed ?? 0)
                    }
                    let total = layers.values.reduce(Int64(0)) { $0 + $1.total }
                    let done = layers.values.reduce(Int64(0)) { $0 + $1.done }
                    if total > 0 { self.progress[model] = Double(done) / Double(total) }
                    self.pullStatus[model] = p.status.hasPrefix("pulling") ? "Downloading" : p.status.capitalized
                }
            } catch {
                self?.pullError = "Couldn't download \(model): \(error.localizedDescription)"
            }
            guard let self else { return }
            self.pulls[model] = nil
            self.progress[model] = nil
            self.pullStatus[model] = nil
            await self.refresh()
        }
    }

    func requestVoice() {
        if Permissions.voice == .denied {
            Permissions.openVoiceSettings()
            return
        }
        Permissions.requestVoice { [weak self] granted in
            Task { @MainActor in
                await self?.refresh()
                if granted { NotificationCenter.default.post(name: .voiceAccessGranted, object: nil) }
            }
        }
    }

    func requestScreen() {
        if Permissions.screen == .notDetermined && !UserDefaults.standard.bool(forKey: "askedScreenAccess") {
            UserDefaults.standard.set(true, forKey: "askedScreenAccess")
            ScreenCapture.requestPermission()
        } else {
            ScreenCapture.openSettings()
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await refresh()
        }
    }
}

extension Notification.Name {
    static let voiceAccessGranted = Notification.Name("AtlasAI.voiceAccessGranted")
}
