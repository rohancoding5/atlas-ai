import Foundation

@MainActor
final class CommandRouter {
    private let chatVM: ChatViewModel
    private let panelState: PanelState
    private let mapWindow: MapWindowController
    private let taskList: TaskListWindowController
    private let confirm: ConfirmWindowController

    var onNonChatActionHandled: (() -> Void)?

    init(
        chatVM: ChatViewModel,
        panelState: PanelState,
        mapWindow: MapWindowController,
        taskList: TaskListWindowController,
        confirm: ConfirmWindowController
    ) {
        self.chatVM = chatVM
        self.panelState = panelState
        self.mapWindow = mapWindow
        self.taskList = taskList
        self.confirm = confirm
    }

    func handle(_ word: WakeWord, command: String) {
        DebugLog.log("command \(word.rawValue): \"\(command)\"")
        switch word {
        case .rex: handleRex(command)
        case .atlas: handleAtlas(command)
        case .jarvis: handleJarvis(command)
        }
    }

    private func handleRex(_ command: String) {
        guard !command.isEmpty else { return }
        panelState.peek()
        chatVM.sendDirect(text: command, model: .rex, viaVoice: true)
    }

    private func handleAtlas(_ command: String) {
        panelState.peek()
        let request = command.isEmpty ? "What is on my screen right now?" : command
        chatVM.sendDirect(text: request, model: .atlas, captureScreen: true, viaVoice: true)
    }

    private func handleJarvis(_ command: String) {
        let lower = command.lowercased()

        if lower.hasPrefix("run "), let range = command.range(of: "run ", options: .caseInsensitive) {
            guard SettingsStore.shared.shellCommandsEnabled else {
                chatVM.speech.speak("Shell commands are turned off in settings.")
                onNonChatActionHandled?()
                return
            }
            let shellCommand = String(command[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            guard !shellCommand.isEmpty else { return }
            confirm.ask("Run `\(shellCommand)`?") { [weak self] in
                ShellRunner.run(shellCommand) { summary in
                    self?.chatVM.speech.speak(summary)
                }
            }
            onNonChatActionHandled?()
            return
        }

        if lower.hasPrefix("open ") {
            let appName = String(lower.dropFirst("open ".count)).trimmingCharacters(in: .whitespaces)
            guard !appName.isEmpty else { return }
            confirm.ask("Open \(appName.capitalized)?") { [weak self] in
                if !AppLauncher.launch(named: appName) {
                    self?.chatVM.speech.speak("I couldn't find an app called \(appName).")
                }
            }
            onNonChatActionHandled?()
            return
        }

        if lower.contains("map") {
            let place = extractPlace(from: lower)
            guard !place.isEmpty else { return }
            mapWindow.show(place: place) { [weak self] found in
                if !found { self?.chatVM.speech.speak("I couldn't find \(place) on the map.") }
            }
            onNonChatActionHandled?()
            return
        }

        if lower.contains("task") {
            if lower.hasPrefix("add") || lower.contains("add a task") || lower.contains("add task") {
                let text = stripTaskPrefix(lower)
                if !text.isEmpty { taskList.store.add(text) }
            }
            taskList.show()
            onNonChatActionHandled?()
            return
        }

        guard !command.isEmpty else { return }
        chatVM.sendVoiceOnly(text: command, ollamaModel: ModelCatalog.text)
    }

    private func extractPlace(from text: String) -> String {
        for separator in [" of ", " for ", " to ", " in "] {
            if let range = text.range(of: separator) {
                return String(text[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            }
        }
        return text.replacingOccurrences(of: "map", with: "").trimmingCharacters(in: .whitespaces)
    }

    private func stripTaskPrefix(_ text: String) -> String {
        var result = text
        for phrase in ["add a task to ", "add a task ", "add task to ", "add task "] {
            if result.hasPrefix(phrase) {
                result = String(result.dropFirst(phrase.count))
                break
            }
        }
        return result.trimmingCharacters(in: .whitespaces)
    }
}
