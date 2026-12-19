import Foundation
import Speech
import AVFoundation

enum WakeWord: String, CaseIterable {
    case rex, jarvis, atlas

    var phrase: String {
        "hey \(rawValue)"
    }
}

@MainActor
final class WakeWordListener: NSObject, ObservableObject {
    @Published var isActive = false

    private var recognizer: SFSpeechRecognizer?
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var settleTimer: Timer?

    private var generation = 0
    private var lastSessionStart = Date.distantPast

    private let minRestartInterval: TimeInterval = 1.5

    var onWake: ((WakeWord, String) -> Void)?

    var onWakeWordHeard: ((WakeWord) -> Void)?

    var onWakeWordGaveUp: (() -> Void)?

    @discardableResult
    func start() -> Bool {
        guard !isActive else { return true }
        guard Permissions.voice.isGranted else {
            DebugLog.log("Wake words are off: microphone and speech access not granted")
            return false
        }
        beginSession()
        return true
    }

    func stop() {
        guard isActive else { return }
        isActive = false
        generation += 1
        pendingWakeWord = nil
        settleTimer?.invalidate()
        task?.cancel()
        request?.endAudio()
        task = nil
        request = nil
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
    }

    private func beginSession() {
        if recognizer == nil {
            recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        }
        guard let recognizer, recognizer.isAvailable else {
            DebugLog.log("WakeWordListener.beginSession: recognizer unavailable")
            return
        }
        isActive = true
        DebugLog.log("WakeWordListener session began")

        if !audioEngine.isRunning {
            let node = audioEngine.inputNode
            let format = node.outputFormat(forBus: 0)
            node.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
                self?.request?.append(buffer)
            }
            audioEngine.prepare()
            try? audioEngine.start()
        }

        startRecognitionRequest(recognizer: recognizer, generation: generation)
    }

    private func startRecognitionRequest(recognizer: SFSpeechRecognizer, generation: Int) {
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.requiresOnDeviceRecognition = true
        request = req
        lastSessionStart = Date()

        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            Task { @MainActor in
                guard let self, generation == self.generation else { return }
                if let result {
                    self.handleTranscript(result.bestTranscription.formattedString, generation: generation)
                }
                if let error {
                    DebugLog.log("WakeWordListener task error: \(error.localizedDescription)")
                }
                if error != nil || result?.isFinal == true {
                    self.scheduleRestart(currentGeneration: generation)
                }
            }
        }
    }

    private var pendingWakeWord: (word: WakeWord, since: Date)?
    private var maxWaitForCommand: TimeInterval { SettingsStore.shared.wakeWordCommandTimeout }

    private func handleTranscript(_ text: String, generation: Int) {
        settleTimer?.invalidate()
        settleTimer = Timer.scheduledTimer(withTimeInterval: 1.1, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, generation == self.generation else { return }
                self.processSettledUtterance(text, generation: generation)
            }
        }
    }

    private func processSettledUtterance(_ text: String, generation: Int) {
        DebugLog.log("WakeWordListener heard: \"\(text)\"")
        let lower = text.lowercased()

        if let pending = pendingWakeWord {
            let expired = Date().timeIntervalSince(pending.since) > maxWaitForCommand
            if !expired {
                let command = lower.trimmingCharacters(in: .whitespacesAndPunctuation)
                pendingWakeWord = nil
                if !command.isEmpty {
                    DebugLog.log("WakeWordListener MATCHED \(pending.word.rawValue) (pending) command=\"\(command)\"")
                    onWake?(pending.word, command)
                    scheduleRestart(currentGeneration: generation)
                    return
                }

                pendingWakeWord = pending
                scheduleRestart(currentGeneration: generation)
                return
            }
            DebugLog.log("WakeWordListener gave up waiting for a command after \(pending.word.rawValue)")
            pendingWakeWord = nil
            onWakeWordGaveUp?()
        }

        var best: (word: WakeWord, range: Range<String.Index>)?
        for word in WakeWord.allCases {
            if let range = lower.range(of: word.phrase) {
                if best == nil || range.lowerBound > best!.range.lowerBound {
                    best = (word, range)
                }
            }
        }

        if let match = best {
            let commandStart = match.range.upperBound
            let command = commandStart < lower.endIndex
                ? String(lower[commandStart...]).trimmingCharacters(in: .whitespacesAndPunctuation)
                : ""

            if command.isEmpty {
                DebugLog.log("WakeWordListener heard \(match.word.rawValue) with no command yet — will treat the next utterance as the command")
                pendingWakeWord = (match.word, Date())
                onWakeWordHeard?(match.word)
            } else {
                DebugLog.log("WakeWordListener MATCHED \(match.word.rawValue) command=\"\(command)\"")
                onWake?(match.word, command)
            }
        }
        scheduleRestart(currentGeneration: generation)
    }

    private func scheduleRestart(currentGeneration: Int) {
        guard isActive, currentGeneration == generation else { return }
        generation += 1
        task?.cancel()
        request?.endAudio()

        let elapsed = Date().timeIntervalSince(lastSessionStart)
        let delay = max(0, minRestartInterval - elapsed)
        let nextGeneration = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.isActive, nextGeneration == self.generation, let recognizer = self.recognizer else { return }
            self.startRecognitionRequest(recognizer: recognizer, generation: nextGeneration)
        }
    }
}

private extension CharacterSet {
    static var whitespacesAndPunctuation: CharacterSet {
        CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",.!?"))
    }
}
