import AppKit
import Combine
import WebKit

final class AtlasWebView: WKWebView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class AtlasBridge: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    let webView: AtlasWebView
    private let vm: ChatViewModel
    private let state: PanelState
    private let setup: SetupModel
    private let settings = SettingsStore.shared
    var wakeActive: () -> Bool = { false }
    var onToggleWake: (Bool) -> Void = { _ in }
    var onShowTasks: () -> Void = {}
    var onSetupDone: () -> Void = {}
    var onVoiceCancel: () -> Void = {}
    var tasks: TaskStore?

    private var voice: [String: Any] = ["state": "idle", "label": ""]

    func setVoice(_ state: String, label: String) {
        let next: [String: Any] = ["state": state, "label": label]
        if (voice["state"] as? String) == state && (voice["label"] as? String) == label { return }
        voice = next
        schedulePush()
    }

    func observeTasks(_ store: TaskStore) {
        tasks = store
        store.objectWillChange.sink { [weak self] in self?.schedulePush() }.store(in: &cancellables)
    }

    private var cancellables = Set<AnyCancellable>()
    private var pushScheduled = false
    private var loaded = false
    private var pendingOpen: String?

    init(vm: ChatViewModel, state: PanelState, setup: SetupModel, frame: NSRect) {
        self.vm = vm
        self.state = state
        self.setup = setup

        let config = WKWebViewConfiguration()
        let controller = WKUserContentController()
        config.userContentController = controller
        config.preferences.setValue(true, forKey: "developerExtrasEnabled")
        webView = AtlasWebView(frame: frame, configuration: config)
        super.init()

        controller.add(WeakHandler(self), name: "atlas")
        webView.setValue(false, forKey: "drawsBackground")
        webView.navigationDelegate = self
        if #available(macOS 13.3, *) { webView.isInspectable = true }
        webView.autoresizingMask = [.width, .height]

        if let index = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "web") {
            webView.loadFileURL(index, allowingReadAccessTo: index.deletingLastPathComponent())
        } else {
            DebugLog.log("Web UI bundle missing")
        }
        observe()
    }

    private func observe() {
        let triggers: [AnyPublisher<Void, Never>] = [
            vm.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            vm.speech.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            setup.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            settings.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            state.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
        ]
        Publishers.MergeMany(triggers).sink { [weak self] in self?.schedulePush() }.store(in: &cancellables)
        vm.speech.onLevel = { [weak self] level in
            self?.evaluate("{\"type\":\"level\",\"value\":\(String(format: "%.3f", level))}")
        }
    }

    func schedulePush() {
        guard !pushScheduled else { return }
        pushScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
            guard let self else { return }
            pushScheduled = false
            pushState()
        }
    }

    private func pushState() {
        guard loaded else { return }
        let snapshot: [String: Any] = ["type": "state", "state": snapshotDict()]
        guard let data = try? JSONSerialization.data(withJSONObject: snapshot),
              let json = String(data: data, encoding: .utf8) else { return }
        evaluate(json)
    }

    private func evaluate(_ json: String) {
        guard loaded else { return }
        webView.evaluateJavaScript("window.__atlas && window.__atlas.receive(\(json))", completionHandler: nil)
    }

    func open(_ what: String) {
        guard loaded else { pendingOpen = what; return }
        evaluate("{\"type\":\"open\",\"what\":\"\(what)\"}")
    }

    func focusComposer() { evaluate("{\"type\":\"focus\"}") }

    private func snapshotDict() -> [String: Any] {
        func list(_ messages: [ChatMessage]) -> [[String: Any]] {
            messages.map { m in
                var d: [String: Any] = ["id": m.id.uuidString, "role": m.role.rawValue, "text": m.text, "date": m.date.timeIntervalSince1970 * 1000]
                if let via = m.via { d["via"] = via }
                if let seconds = m.seconds { d["seconds"] = seconds }
                if m.pending { d["pending"] = true }
                return d
            }
        }
        func perm(_ p: PermissionState) -> String {
            switch p { case .granted: "granted"; case .denied: "denied"; case .notDetermined: "notDetermined" }
        }
        func engine(_ s: OllamaState) -> String {
            switch s { case .checking: "checking"; case .running: "running"; case .notRunning: "notRunning"; case .notInstalled: "notInstalled" }
        }
        func model(_ name: String, _ size: String, _ installed: Bool) -> [String: Any] {
            ["name": name, "size": size, "installed": installed,
             "progress": setup.progress[name] as Any? ?? NSNull(), "status": setup.pullStatus[name] as Any? ?? NSNull()]
        }
        return [
            "expanded": state.isExpanded,
            "persona": vm.selectedModel.rawValue,
            "messages": ["rex": list(vm.rexMessages), "atlas": list(vm.atlasMessages)],
            "thinking": vm.isThinking,
            "streaming": vm.isStreaming,
            "attachScreen": vm.attachScreen,
            "listening": vm.speech.isListening,
            "speaking": vm.speech.isSpeaking,
            "transcript": vm.speech.liveTranscript,
            "wakeActive": wakeActive(),
            "voice": voice,
            "tasks": (tasks?.tasks ?? []).map { ["id": $0.id.uuidString, "text": $0.text, "done": $0.done] },
            "neural": vm.speech.usingNeuralVoice,
            "setup": [
                "ollama": engine(setup.ollama),
                "text": model(ModelCatalog.text, ModelCatalog.textSizeLabel, setup.textInstalled),
                "vision": model(ModelCatalog.vision, ModelCatalog.visionSizeLabel, setup.visionInstalled),
                "agent": model(ModelCatalog.agent, ModelCatalog.size(ModelCatalog.agent), setup.agentInstalled),
                "visionIsChat": ModelCatalog.visionIsChat,
                "agentIsChat": ModelCatalog.agent == ModelCatalog.text,
                "tier": ModelCatalog.tier,
                "openclaw": setup.openclaw.rawValue,
                "onCPU": setup.onCPU,
                "voice": perm(setup.voice),
                "screen": perm(setup.screen),
                "error": setup.pullError as Any? ?? NSNull(),
            ],
            "settings": [
                "voice": settings.kokoroVoice,
                "voices": vm.speech.usingNeuralVoice ? SettingsStore.availableKokoroVoices : [],
                "shell": settings.shellCommandsEnabled,
                "wakeTimeout": settings.wakeWordCommandTimeout,
                "volume": settings.speechVolume,
            ],
        ]
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        DebugLog.log("Web UI failed: \(error.localizedDescription)")
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        DebugLog.log("Web UI failed to start: \(error.localizedDescription)")
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        DebugLog.log("Web UI process ended, reloading")
        loaded = false
        webView.reload()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        DebugLog.log("Web UI loaded")
        loaded = true
        pushState()

        if let arg = CommandLine.arguments.first(where: { $0.hasPrefix("--eval=") }),
           let script = try? String(contentsOfFile: String(arg.dropFirst(7)), encoding: .utf8) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                self?.webView.evaluateJavaScript(script) { _, error in
                    if let error { DebugLog.log("eval error: \(error)") }
                }
            }
        }
        if let what = pendingOpen {
            pendingOpen = nil
            open(what)
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        handle(type, body)
    }

    private func handle(_ type: String, _ body: [String: Any]) {
        let text = body["text"] as? String ?? ""
        switch type {
        case "ready":
            loaded = true
            pushState()
        case "send":
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            vm.sendDirect(text: trimmed, model: vm.selectedModel, captureScreen: vm.selectedModel == .atlas && vm.attachScreen)
        case "stop":
            vm.cancelCurrent()
        case "persona":
            if let p = body["persona"] as? String, let model = AgentModel(rawValue: p) { vm.selectedModel = model }
        case "attachScreen":
            vm.attachScreen = body["on"] as? Bool ?? true
        case "clear":
            vm.clear()
        case "delete":
            if let id = (body["id"] as? String).flatMap(UUID.init(uuidString:)),
               let model = (body["persona"] as? String).flatMap(AgentModel.init(rawValue:)) {
                vm.deleteMessage(id: id, persona: model)
            }
        case "copy":
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        case "speak":
            vm.speech.speak(text)
        case "testVoice":
            vm.speech.speak("Hi, I'm Atlas. This is how I sound.")
        case "save":
            save(text, persona: body["persona"] as? String ?? "rex")
        case "share":
            share(text, rect: body["rect"] as? [String: Double])
        case "voiceStart":
            vm.startPushToTalk()
        case "voiceStop":
            vm.finishVoiceInput(send: true)
        case "voiceCancel":
            vm.finishVoiceInput(send: false)
        case "hold":
            state.setHold(body["key"] as? String ?? "page", body["on"] as? Bool ?? false)
        case "setting":
            applySetting(body["key"] as? String ?? "", body["value"])
        case "wake":
            onToggleWake(body["on"] as? Bool ?? true)
            schedulePush()
        case "tasks":
            onShowTasks()
        case "taskAdd":
            tasks?.add(text)
        case "taskToggle", "taskRemove":
            if let id = (body["id"] as? String).flatMap(UUID.init(uuidString:)),
               let task = tasks?.tasks.first(where: { $0.id == id }) {
                if type == "taskToggle" { tasks?.toggle(task) } else { tasks?.remove(task) }
            }
        case "voiceCancelAll":
            onVoiceCancel()
        case "setupDone":
            UserDefaults.standard.set(true, forKey: "didSeeSetup")
            onSetupDone()
        case "pull":
            switch body["model"] as? String {
            case "vision": setup.pull(ModelCatalog.vision)
            case "agent": setup.pull(ModelCatalog.agent)
            default: setup.pull(ModelCatalog.text)
            }
        case "openclawSetup":
            setup.setUpOpenClaw()
        case "restartOllama":
            setup.restartOllama()
        case "startOllama":
            setup.startOllama()
        case "openOllamaDownload":
            setup.openOllamaDownload()
        case "requestVoice":
            setup.requestVoice()
        case "requestScreen":
            setup.requestScreen()
        default:
            DebugLog.log("bridge: unknown action \(type)")
        }
    }

    private func applySetting(_ key: String, _ value: Any?) {
        switch key {
        case "voice": if let v = value as? String { settings.kokoroVoice = v }
        case "shell": if let v = value as? Bool { settings.shellCommandsEnabled = v }
        case "wakeTimeout": if let v = value as? Double { settings.wakeWordCommandTimeout = v }
        case "volume": if let v = value as? Double { settings.speechVolume = min(1, max(0, v)) }
        default: break
        }
    }

    private func save(_ text: String, persona: String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(persona == "atlas" ? "Atlas" : "Rex") reply.md"
        panel.allowedContentTypes = [.init(filenameExtension: "md") ?? .plainText]
        panel.level = .modalPanel
        state.setHold("save", true)
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { [weak self] response in
            if response == .OK, let url = panel.url {
                try? text.write(to: url, atomically: true, encoding: .utf8)
            }
            self?.state.setHold("save", false)
        }
    }

    private func share(_ text: String, rect: [String: Double]?) {
        let picker = NSSharingServicePicker(items: [text])
        var r = NSRect(x: rect?["x"] ?? 0, y: rect?["y"] ?? 0, width: rect?["w"] ?? 32, height: rect?["h"] ?? 32)
        if !webView.isFlipped { r.origin.y = webView.bounds.height - r.origin.y - r.height }
        state.setHold("share", true)
        picker.show(relativeTo: r, of: webView, preferredEdge: .minY)
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in self?.state.setHold("share", false) }
    }
}

private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: (NSObject & WKScriptMessageHandler)?
    init(_ target: NSObject & WKScriptMessageHandler) { self.target = target }
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(c, didReceive: message)
    }
}
