import Foundation
import Combine
import SwiftUI

@MainActor
final class Orchestrator {
    private let panelState = PanelState()
    private let chatVM = ChatViewModel()
    private let setup = SetupModel()
    private lazy var edgePanel = EdgePanelController(
        state: panelState, vm: chatVM, setup: setup,
        onOpenSetup: { [weak self] in self?.showSetup() },
        onOpenSettings: { [weak self] in self?.showSettings() }
    )

    private let wakeListener = WakeWordListener()
    private let mapWindow = MapWindowController()
    private let taskList = TaskListWindowController()
    private let confirm = ConfirmWindowController()
    private lazy var router = CommandRouter(
        chatVM: chatVM, panelState: panelState, mapWindow: mapWindow, taskList: taskList, confirm: confirm
    )

    private var cancellables = Set<AnyCancellable>()
    private var didPreload = false

    func start() {
        edgePanel.show()
        if let bridge = edgePanel.bridge {
            bridge.wakeActive = { [weak self] in self?.wakeListener.isActive ?? false }
            bridge.onToggleWake = { [weak self] on in
                guard let self else { return }
                if on != wakeListener.isActive { toggleWakeWordListening() }
            }
            bridge.onShowTasks = { [weak self] in self?.showTasks() }
            bridge.observeTasks(taskList.store)
            bridge.onVoiceCancel = { [weak self] in self?.chatVM.cancelCurrent() }
            taskList.onShow = { [weak self] in self?.openInPanel("tasks") }
        }
        setup.startMonitoring()

        router.onNonChatActionHandled = { [weak self] in self?.edgePanel.bridge?.setVoice("idle", label: "") }
        wireWakeWords()
        wireOrb()
        preloadWhenReady()
        setup.$openclaw.sink { [weak self] state in self?.chatVM.setAgentState(state) }.store(in: &cancellables)
        showSetupIfNeeded()
        applyLaunchFlags()
    }

    private func showSetupIfNeeded() {
        Task {
            await setup.refresh()
            if setup.ollama == .checking {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                await setup.refresh()
            }
            if !UserDefaults.standard.bool(forKey: "didSeeSetup") || !setup.engineReady {
                showSetup()
            }
        }
    }

    func showSetup() { openInPanel("setup") }
    func showSettings() { openInPanel("settings") }

    private func openInPanel(_ what: String) {
        panelState.setHold("overlay", true)
        panelState.peek()
        NSApp.activate(ignoringOtherApps: true)
        edgePanel.bridge?.open(what)
    }
    func showTasks() { taskList.show() }

    func togglePanel() {
        if panelState.isExpanded { panelState.collapseNow() } else { panelState.peek() }
    }

    private func preloadWhenReady() {
        setup.$ollama.combineLatest(setup.$textInstalled)
            .sink { [weak self] ollama, installed in
                guard let self, !didPreload, ollama == .running, installed else { return }
                didPreload = true

                Task {
                    try? await Task.sleep(for: .seconds(6))
                    DebugLog.log("Preloading \(ModelCatalog.text)")
                    await OllamaClient.preload(model: ModelCatalog.text)
                }
            }
            .store(in: &cancellables)
    }

    private func wireWakeWords() {
        wakeListener.onWake = { [weak self] word, command in self?.router.handle(word, command: command) }
        wakeListener.onWakeWordHeard = { [weak self] word in
            self?.edgePanel.bridge?.setVoice("listening", label: Self.name(for: word))
        }
        wakeListener.onWakeWordGaveUp = { [weak self] in self?.edgePanel.bridge?.setVoice("idle", label: "") }
        wakeListener.start()

        NotificationCenter.default.publisher(for: .voiceAccessGranted)
            .sink { [weak self] _ in self?.wakeListener.start() }
            .store(in: &cancellables)
    }

    var isWakeWordActive: Bool { wakeListener.isActive }

    func toggleWakeWordListening() {
        if wakeListener.isActive {
            wakeListener.stop()
        } else if !wakeListener.start() {
            showSetup()
        }
    }

    private func wireOrb() {
        Publishers.CombineLatest4(
            chatVM.speech.$isListening, chatVM.speech.$isSpeaking, chatVM.$isThinking, chatVM.$isStreaming
        )
        .sink { [weak self] listening, speaking, thinking, streaming in
            self?.updateOrb(listening: listening, speaking: speaking, thinking: thinking, streaming: streaming)
        }
        .store(in: &cancellables)
    }

    private func updateOrb(listening: Bool, speaking: Bool, thinking: Bool, streaming: Bool) {
        panelState.isPinned = panelState.isExpanded && (listening || speaking || thinking || streaming)

        let bridge = edgePanel.bridge
        if speaking {
            bridge?.setVoice("speaking", label: chatVM.activeLabel)
        } else if thinking && chatVM.voiceDriven {
            bridge?.setVoice("thinking", label: chatVM.activeLabel)
        } else if listening && chatVM.voiceDriven {
            bridge?.setVoice("listening", label: chatVM.activeLabel)
        } else {
            bridge?.setVoice("idle", label: "")
        }
    }

    private static func name(for word: WakeWord) -> String {
        switch word {
        case .rex: "Rex"
        case .atlas: "Atlas"
        case .jarvis: "Jarvis"
        }
    }

    func shutdown() {
        chatVM.speech.shutdown()
    }

    private func applyLaunchFlags() {
        let args = CommandLine.arguments
        func value(_ prefix: String) -> String? {
            args.first(where: { $0.hasPrefix(prefix) }).map { String($0.dropFirst(prefix.count)) }
        }
        if args.contains("--demo") { chatVM.loadDemoConversation() }
        if args.contains("--atlas") { chatVM.selectedModel = .atlas }
        if args.contains("--expand") { panelState.setHold("flag", true); panelState.peek() }
        if args.contains("--setup") { showSetup() }
        if args.contains("--settings") { showSettings() }
        if args.contains("--tasks") { showTasks() }
        if let place = value("--map=") { mapWindow.show(place: place) }
        if let orbState = value("--orb=") {
            edgePanel.bridge?.setVoice(orbState, label: "Jarvis")
        }
    }
}
