import Foundation
import SwiftUI
import Combine

enum AgentModel: String, CaseIterable, Identifiable {
    case rex
    case atlas

    var id: String { rawValue }
    var displayName: String { rawValue.capitalized }
    var ollamaModel: String { self == .rex ? ModelCatalog.text : ModelCatalog.vision }
    var accent: Color { self == .rex ? Theme.rex : Theme.atlas }
    var tagline: String { self == .rex ? "Chat and reasoning" : "Sees your screen" }

    var placeholder: String {
        self == .rex ? "Ask Rex anything" : "Ask Atlas about your screen"
    }

    var systemPrompt: String {
        switch self {
        case .rex:
            return "You are Rex, a sharp and direct AI assistant that lives in a macOS sidebar and runs " +
                "entirely on the user's own computer. Be candid and substantive, not generic or " +
                "hedging. Keep replies tight, a few sentences unless the question genuinely needs " +
                "more. Never say you are \"just a language model\"."
        case .atlas:
            return "You are Atlas, the vision half of a local assistant. You are given a screenshot. " +
                "Describe what is actually relevant to what was asked, not a generic rundown of " +
                "everything visible. Be concise and concrete. You are a small model and prone to " +
                "misreading text: when any text, brand name, title, or label is visible, read it " +
                "carefully and transcribe it exactly as written rather than guessing a plausible " +
                "name. If something is too small to read with confidence, say so."
        }
    }
}

let jarvisSystemPrompt =
    "You are Jarvis, a voice assistant. Every reply you give is spoken aloud, never shown as text. " +
    "Keep replies SHORT, almost always one or two sentences, like a real spoken conversation. No " +
    "markdown, lists, or formatting of any kind, only plain spoken sentences. Be direct, warm, " +
    "and a little witty."

struct ChatMessage: Identifiable, Codable {
    let id = UUID()
    let role: Role
    var text: String
    let date = Date()

    var via: String? = nil

    var seconds: Double? = nil

    var pending = false
    enum Role: String, Codable { case user, assistant }

    private enum CodingKeys: String, CodingKey { case role, text, date, via, seconds }
}

@MainActor
final class ChatViewModel: ObservableObject {
    @Published var selectedModel: AgentModel = .rex {
        didSet {
            guard oldValue != selectedModel else { return }
            messages = messagesFor(selectedModel)
        }
    }
    @Published var messages: [ChatMessage] = []
    @Published var draft: String = ""

    @Published var isThinking = false

    @Published var isStreaming = false

    @Published var voiceDriven = false

    @Published var attachScreen = true

    @Published var activeLabel: String = AgentModel.rex.displayName
    @Published var activeAccent: Color = Theme.rex

    let speech = SpeechManager()
    private var currentTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()
    @Published private(set) var jarvisConversationActive = false

    @Published private(set) var rexMessages: [ChatMessage] = []
    @Published private(set) var atlasMessages: [ChatMessage] = []
    private var rexHistory: [ChatTurn] = []
    private var jarvisHistory: [ChatTurn] = []
    private var jarvisOllamaModel = ModelCatalog.text

    private static let contextCharBudget = 7000

    init() {
        observeJarvisConversationContinuation()

        Task {
            let snapshot = await Task.detached { ConversationStore.load() }.value

            guard rexMessages.isEmpty, atlasMessages.isEmpty else { return }
            rexMessages = snapshot.rexMessages
            atlasMessages = snapshot.atlasMessages
            rexHistory = snapshot.rexHistory
            messages = messagesFor(selectedModel)
        }
    }

    func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        draft = ""
        sendDirect(text: text, model: selectedModel, captureScreen: selectedModel == .atlas && attachScreen)
    }

    func sendDirect(text: String, model: AgentModel, captureScreen: Bool = false, speakReply: Bool = false, viaVoice: Bool = false) {
        endJarvisConversation()
        voiceDriven = viaVoice
        currentTask?.cancel()
        speech.stopSpeaking()
        selectedModel = model
        activeLabel = model.displayName
        activeAccent = model.accent
        appendMessage(ChatMessage(role: .user, text: text), for: model)
        isThinking = true
        DebugLog.log("send \(model.rawValue): \"\(text)\" screen=\(captureScreen)")

        currentTask = Task {
            if model == .rex, QuickActions.looksLikeAction(text) {
                switch await QuickActions.route(text) {
                case .done(let summary):
                    guard !Task.isCancelled else { return }
                    isThinking = false
                    var reply = ChatMessage(role: .assistant, text: summary)
                    reply.via = "mac"
                    appendMessage(reply, for: model)
                    if speakReply { speech.speak(summary) }
                    return
                case .agent:
                    guard !Task.isCancelled else { return }
                    isThinking = false
                    startAgentTask(text, for: model, speakReply: speakReply)
                    return
                case .chat:
                    break
                }
            }

            var image: String?
            if model == .atlas && captureScreen {
                image = await ScreenCapture.captureBase64()
                if image == nil && !Task.isCancelled {
                    isThinking = false
                    appendMessage(ChatMessage(
                        role: .assistant,
                        text: "I can't see your screen yet. Allow Screen Recording for Atlas AI in System Settings, or turn off \"Include screen\" to chat without it."
                    ), for: model)
                    return
                }
            }

            let stream: AsyncThrowingStream<String, Error>
            var contextForReply: [ChatTurn] = []
            if model == .atlas {
                stream = OllamaClient.streamGenerate(
                    model: model.ollamaModel,
                    prompt: model.systemPrompt + "\n\nRequest: " + text,
                    imageBase64: image
                )
            } else {
                contextForReply = trimmedForContext(rexHistory) + [ChatTurn(role: "user", content: text)]
                stream = OllamaClient.streamChat(model: model.ollamaModel, history: contextForReply, systemPrompt: model.systemPrompt)
            }

            var reply = ""
            var replyID: UUID?
            var lastFlush = Date.distantPast
            do {
                for try await piece in stream {
                    if Task.isCancelled { break }
                    reply += piece
                    if replyID == nil {
                        var first = ChatMessage(role: .assistant, text: reply)
                        first.via = "ollama"
                        replyID = appendMessage(first, for: model, persist: false)
                        isThinking = false
                        isStreaming = true
                    } else if Date().timeIntervalSince(lastFlush) > 0.03 {
                        updateMessage(replyID!, text: reply, for: model)
                        lastFlush = Date()
                    }
                }
            } catch {
                if !Task.isCancelled {
                    DebugLog.log("stream error: \(error)")
                    let text = (error as? OllamaError)?.errorDescription ?? error.localizedDescription
                    if let id = replyID { updateMessage(id, text: reply + "\n\n" + text, for: model) }
                    else { appendMessage(ChatMessage(role: .assistant, text: text), for: model) }
                    isThinking = false
                    isStreaming = false
                    return
                }
            }

            isThinking = false
            isStreaming = false
            if let id = replyID {
                updateMessage(id, text: reply, for: model)
            } else if !Task.isCancelled {
                appendMessage(ChatMessage(role: .assistant, text: "I didn't get a response. Try asking again."), for: model)
            }
            if model == .rex && !reply.isEmpty {
                rexHistory = Array((contextForReply + [ChatTurn(role: "assistant", content: reply)]).suffix(40))
            }
            persist()
            if speakReply, !reply.isEmpty, !Task.isCancelled { speech.speak(reply) }
        }
    }

    private func trimmedForContext(_ history: [ChatTurn]) -> [ChatTurn] {
        var budget = Self.contextCharBudget
        var kept: [ChatTurn] = []
        for turn in history.reversed() {
            budget -= turn.content.count
            if budget < 0 && !kept.isEmpty { break }
            kept.append(turn)
        }
        return kept.reversed()
    }

    @Published private(set) var agentState: OpenClawState = .notInstalled
    private var agentTasks: [UUID: Task<Void, Never>] = [:]

    func setAgentState(_ state: OpenClawState) {
        if agentState != state { agentState = state }
    }

    private func startAgentTask(_ text: String, for model: AgentModel, speakReply: Bool) {
        var card = ChatMessage(role: .assistant, text: "")
        card.via = "openclaw"
        card.pending = true
        let id = appendMessage(card, for: model, persist: false)

        guard agentState == .ready else {
            let why = agentState == .notInstalled
                ? "That needs the app agent, OpenClaw, which isn't set up yet. Open Setup from the menu to add it. It runs on this Mac only."
                : "The app agent, OpenClaw, is still starting. Try again in a few seconds."
            finishAgentCard(id, text: why, seconds: nil, for: model)
            return
        }

        let started = Date()
        agentTasks[id] = Task {
            var reply = ""
            var lastFlush = Date.distantPast
            do {
                for try await piece in OpenClawClient.run(text, session: "atlas-\(model.rawValue)") {
                    if Task.isCancelled { break }
                    reply += piece
                    if Date().timeIntervalSince(lastFlush) > 0.05 {
                        updateMessage(id, text: reply, for: model)
                        lastFlush = Date()
                    }
                }
            } catch {
                if !Task.isCancelled {
                    DebugLog.log("openclaw error: \(error)")
                    reply = reply.isEmpty ? "OpenClaw couldn't finish that: \(error.localizedDescription)" : reply
                }
            }
            let final = Task.isCancelled ? (reply.isEmpty ? "Stopped." : reply + " (stopped)") : (reply.isEmpty ? "Done." : reply)
            finishAgentCard(id, text: final, seconds: Date().timeIntervalSince(started), for: model)
            agentTasks[id] = nil
            if speakReply, !Task.isCancelled { speech.speak(final) }
        }
    }

    private func finishAgentCard(_ id: UUID, text: String, seconds: Double?, for model: AgentModel) {
        func apply(_ array: inout [ChatMessage]) {
            if let i = array.lastIndex(where: { $0.id == id }) {
                array[i].text = text
                array[i].pending = false
                array[i].seconds = seconds
            }
        }
        if model == .rex { apply(&rexMessages) } else { apply(&atlasMessages) }
        if model == selectedModel { apply(&messages) }
        persist()
    }

    var agentBusy: Bool { !agentTasks.isEmpty }

    func cancelCurrent() {
        agentTasks.values.forEach { $0.cancel() }
        currentTask?.cancel()
        currentTask = nil
        isThinking = false
        isStreaming = false
        speech.stopSpeaking()
        endJarvisConversation()
    }

    func clear() {
        messages.removeAll()
        if selectedModel == .rex {
            rexMessages.removeAll()
            rexHistory.removeAll()
        } else {
            atlasMessages.removeAll()
        }
        persist()
    }

    func deleteMessage(id: UUID, persona: AgentModel) {
        if persona == .rex {
            if let m = rexMessages.first(where: { $0.id == id }) {
                rexHistory.removeAll { $0.content == m.text }
            }
            rexMessages.removeAll { $0.id == id }
        } else {
            atlasMessages.removeAll { $0.id == id }
        }
        messages = messagesFor(selectedModel)
        persist()
    }

    func startPushToTalk() {
        cancelCurrent()
        speech.requestPermissions { granted in
            guard granted else { return }
            self.voiceDriven = true
            self.speech.startListening { [weak self] _ in self?.finishVoiceInput(send: true) }
        }
    }

    func finishVoiceInput(send shouldSend: Bool) {
        let text = speech.liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        speech.stopListening()
        speech.liveTranscript = ""
        guard shouldSend, !text.isEmpty else { voiceDriven = false; return }
        sendDirect(text: text, model: selectedModel, captureScreen: selectedModel == .atlas && attachScreen, viaVoice: true)
    }

    private func messagesFor(_ model: AgentModel) -> [ChatMessage] {
        model == .rex ? rexMessages : atlasMessages
    }

    @discardableResult
    private func appendMessage(_ message: ChatMessage, for model: AgentModel, persist shouldPersist: Bool = true) -> UUID {
        if model == .rex { rexMessages.append(message) } else { atlasMessages.append(message) }
        if model == selectedModel { messages.append(message) }
        if shouldPersist { persist() }
        return message.id
    }

    private func updateMessage(_ id: UUID, text: String, for model: AgentModel) {
        func apply(_ array: inout [ChatMessage]) {
            if let i = array.lastIndex(where: { $0.id == id }) { array[i].text = text }
        }
        if model == .rex { apply(&rexMessages) } else { apply(&atlasMessages) }
        if model == selectedModel { apply(&messages) }
    }

    private func persist() {
        ConversationStore.save(ConversationSnapshot(
            rexMessages: rexMessages, atlasMessages: atlasMessages, rexHistory: rexHistory
        ))
    }

    func loadDemoConversation() {
        rexMessages = [
            ChatMessage(role: .user, text: "Plan a 10 day trip to Japan. First time, Tokyo and Kyoto for sure."),
            ChatMessage(role: .assistant, text: "Here is a clean shape for it:\n\n**Days 1 to 5, Tokyo.** Shibuya and Shinjuku for the energy, Asakusa and Ueno for the older city, and a day trip to Nikko or Kamakura.\n\n**Days 6 to 9, Kyoto.** Fushimi Inari early, Arashiyama in the afternoon, and Gion in the evening. Add a half day in Nara.\n\n**Day 10, back to Tokyo** for the flight out.\n\nBook the Shinkansen between the two cities a few weeks ahead. Want me to turn this into a day by day itinerary?"),
            ChatMessage(role: .user, text: "Yes, but keep it light. I hate rushing."),
            ChatMessage(role: .assistant, text: "Understood. Two real activities a day, everything else is wandering, food, and rest. I'll start with Tokyo:")
        ]
        for i in rexMessages.indices where rexMessages[i].role == .assistant { rexMessages[i].via = "ollama" }
        func reply(_ text: String, via: String, seconds: Double? = nil) -> ChatMessage {
            var m = ChatMessage(role: .assistant, text: text)
            m.via = via
            m.seconds = seconds
            return m
        }
        rexMessages += [
            ChatMessage(role: .user, text: "Open Calculator"),
            reply("Opened Calculator.", via: "mac"),
            ChatMessage(role: .user, text: "Make a note called Japan with the Tokyo days in it"),
            reply("Created a note called \"Japan\" in Notes with days 1 to 5 in Tokyo.", via: "openclaw", seconds: 41),
        ]
        atlasMessages = []
        messages = messagesFor(selectedModel)
    }

    func startVoiceInput() {
        speech.requestPermissions { granted in
            guard granted else { return }
            self.voiceDriven = true
            self.speech.startListening { [weak self] finalText in
                guard let self else { return }
                self.draft = finalText
                let text = self.draft.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { return }
                self.draft = ""
                self.sendDirect(text: text, model: self.selectedModel, captureScreen: self.selectedModel == .atlas && self.attachScreen, viaVoice: true)
            }
        }
    }

    func stopVoiceInput() {
        speech.stopListening()
    }

    func sendVoiceOnly(text: String, ollamaModel: String) {
        currentTask?.cancel()
        speech.stopSpeaking()
        voiceDriven = true
        jarvisConversationActive = true
        jarvisOllamaModel = ollamaModel
        activeLabel = "Jarvis"
        activeAccent = Theme.jarvis
        isThinking = true
        DebugLog.log("jarvis: \"\(text)\"")

        var history = trimmedForContext(jarvisHistory)
        history.append(ChatTurn(role: "user", content: text))

        currentTask = Task {
            do {
                let reply = try await OllamaClient.chat(model: ollamaModel, history: history, systemPrompt: jarvisSystemPrompt)
                guard !Task.isCancelled else { return }
                history.append(ChatTurn(role: "assistant", content: reply))
                jarvisHistory = history
                isThinking = false
                speech.speak(reply.isEmpty ? "Sorry, I didn't catch that." : reply)
            } catch {
                isThinking = false
                if !Task.isCancelled {
                    DebugLog.log("jarvis error: \(error)")
                    speech.speak("Sorry, I can't reach the local model right now.")
                }
            }
        }
    }

    func endJarvisConversation() {
        guard jarvisConversationActive else { return }
        jarvisConversationActive = false
        jarvisHistory.removeAll()
        speech.stopListening()
    }

    private func observeJarvisConversationContinuation() {
        speech.$isSpeaking
            .removeDuplicates()
            .sink { [weak self] speaking in
                guard let self, !speaking, jarvisConversationActive else { return }
                speech.startListening { [weak self] text in
                    guard let self, jarvisConversationActive else { return }
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    sendVoiceOnly(text: trimmed, ollamaModel: jarvisOllamaModel)
                }
            }
            .store(in: &cancellables)
    }
}
