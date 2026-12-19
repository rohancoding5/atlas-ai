import Foundation
import Speech
import AVFoundation

struct VoiceAssets {
    let python: URL
    let models: URL
}

enum VoiceLocator {
    static func find() -> VoiceAssets? {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let candidates: [(python: URL, models: URL)] = [
            (AppPaths.voiceDir.appendingPathComponent("venv/bin/python3"),
             AppPaths.voiceDir.appendingPathComponent("models")),

            (home.appendingPathComponent("Desktop/RexSidebar/tts/bin/python3"),
             home.appendingPathComponent("Desktop/RexSidebar/kokoro_models"))
        ]
        for c in candidates {
            let hasModel = fm.fileExists(atPath: c.models.appendingPathComponent("kokoro-v1.0.onnx").path)
            let hasVoices = fm.fileExists(atPath: c.models.appendingPathComponent("voices-v1.0.bin").path)
            if fm.isExecutableFile(atPath: c.python.path) && hasModel && hasVoices {
                return VoiceAssets(python: c.python, models: c.models)
            }
        }
        return nil
    }

    static var serverScript: URL? {
        Bundle.main.url(forResource: "kokoro_server", withExtension: "py")
    }
}

@MainActor
final class SpeechManager: NSObject, ObservableObject {
    @Published var isListening = false
    @Published var isSpeaking = false
    @Published var liveTranscript = ""

    var onLevel: ((Double) -> Void)?

    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()
    private let fallbackSynthesizer = AVSpeechSynthesizer()
    private var audioPlayer: AVAudioPlayer?

    private var kokoroProcess: Process?
    private var kokoroStdin: FileHandle?

    @Published private var kokoroReady = false
    private var kokoroBuffer = Data()
    private var kokoroRequestID = 0
    private var kokoroCompletion: ((Int, Result<String, Error>) -> Void)?
    private var kokoroRestartAttempts = 0
    private var isShuttingDown = false

    var usingNeuralVoice: Bool { kokoroReady }

    override init() {
        super.init()
        fallbackSynthesizer.delegate = self

        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in self?.startKokoroServer() }
    }

    deinit {
        kokoroProcess?.terminate()
    }

    private func startKokoroServer() {
        guard let assets = VoiceLocator.find(), let script = VoiceLocator.serverScript else {
            DebugLog.log("Neural voice not installed, using the system voice")
            return
        }

        let process = Process()
        process.executableURL = assets.python
        process.arguments = [script.path, "--models", assets.models.path]
        process.currentDirectoryURL = AppPaths.support
        let stdin = Pipe()
        let stdout = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout

        process.standardError = FileHandle.nullDevice

        process.terminationHandler = { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.isShuttingDown else { return }
                DebugLog.log("Neural voice exited unexpectedly")
                self.kokoroReady = false
                self.kokoroRestartAttempts += 1
                guard self.kokoroRestartAttempts <= 3 else { return }
                try? await Task.sleep(nanoseconds: UInt64(Double(self.kokoroRestartAttempts) * 2_000_000_000))
                guard !self.isShuttingDown else { return }
                self.startKokoroServer()
            }
        }

        stdout.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            Task { @MainActor in self?.handleKokoroOutput(data) }
        }

        do {
            try process.run()
            kokoroProcess = process
            kokoroStdin = stdin.fileHandleForWriting
            DebugLog.log("Neural voice starting")
        } catch {
            DebugLog.log("Failed to start neural voice: \(error)")
        }
    }

    func shutdown() {
        isShuttingDown = true
        kokoroStdin = nil
        kokoroProcess?.terminate()
        kokoroProcess = nil
    }

    private func handleKokoroOutput(_ data: Data) {
        kokoroBuffer.append(data)
        while let newline = kokoroBuffer.range(of: Data([0x0A])) {
            let lineData = kokoroBuffer.subdata(in: kokoroBuffer.startIndex..<newline.lowerBound)
            kokoroBuffer.removeSubrange(kokoroBuffer.startIndex..<newline.upperBound)
            guard let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let status = obj["status"] as? String else { continue }

            switch status {
            case "ready":
                kokoroReady = true
                kokoroRestartAttempts = 0
                DebugLog.log("Neural voice ready")
            case "ok":
                if let out = obj["out"] as? String { kokoroCompletion?(kokoroRequestID, .success(out)) }
            default:
                let message = (obj["message"] as? String) ?? "unknown error"
                kokoroCompletion?(kokoroRequestID, .failure(
                    NSError(domain: "Kokoro", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
                ))
            }
        }
    }

    func speak(_ text: String) {
        let spoken = Self.cleanedForSpeech(text)
        guard !spoken.isEmpty else { return }
        guard kokoroReady, let stdin = kokoroStdin, kokoroProcess?.isRunning == true else {
            speakWithFallback(spoken)
            return
        }
        kokoroRequestID += 1
        let requestID = kokoroRequestID
        let outPath = NSTemporaryDirectory() + "atlas_speech_\(requestID).wav"
        let payload: [String: Any] = ["text": spoken, "voice": SettingsStore.shared.kokoroVoice, "out": outPath]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else {
            speakWithFallback(spoken)
            return
        }

        kokoroCompletion = { [weak self] respondingID, result in
            guard let self, respondingID == requestID else { return }
            switch result {
            case .success(let path): self.playWav(at: path)
            case .failure(let error):
                DebugLog.log("Neural voice error: \(error.localizedDescription)")
                self.speakWithFallback(spoken)
            }
        }
        stdin.write((json + "\n").data(using: .utf8) ?? Data())
    }

    private static func cleanedForSpeech(_ text: String) -> String {
        var s = text
        for token in ["**", "__", "`", "#"] { s = s.replacingOccurrences(of: token, with: "") }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func playWav(at path: String) {
        guard let data = FileManager.default.contents(atPath: path) else {
            DebugLog.log("Neural voice: output missing")
            return
        }
        do {
            let player = try AVAudioPlayer(data: data)
            player.delegate = self
            audioPlayer = player
            player.volume = Float(SettingsStore.shared.speechVolume)
            isSpeaking = true
            player.play()
        } catch {
            DebugLog.log("Neural voice: playback failed: \(error)")
        }
        try? FileManager.default.removeItem(atPath: path)
    }

    private func speakWithFallback(_ text: String) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.bestVoice()
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        utterance.volume = Float(SettingsStore.shared.speechVolume)
        fallbackSynthesizer.speak(utterance)
    }

    func stopSpeaking() {
        audioPlayer?.stop()
        audioPlayer = nil
        isSpeaking = false
        fallbackSynthesizer.stopSpeaking(at: .immediate)
    }

    private static func bestVoice() -> AVSpeechSynthesisVoice? {
        let installed = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "en-US" }
        if let best = installed.filter({ $0.quality == .premium }).first
            ?? installed.filter({ $0.quality == .enhanced }).first {
            return best
        }
        for name in ["Reed", "Alex", "Samantha", "Aaron", "Nathan", "Tom"] {
            if let match = installed.first(where: { $0.name.hasPrefix(name) }) { return match }
        }
        return AVSpeechSynthesisVoice(language: "en-US")
    }

    func requestPermissions(completion: @escaping (Bool) -> Void) {
        Permissions.requestVoice(completion: completion)
    }

    func startListening(onFinal: @escaping (String) -> Void) {
        if recognizer == nil {
            recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        }
        guard !audioEngine.isRunning, let recognizer, recognizer.isAvailable else { return }

        let node = audioEngine.inputNode
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        request = req

        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            guard let self else { return }
            if let result {
                Task { @MainActor in self.liveTranscript = result.bestTranscription.formattedString }
                if result.isFinal {
                    let text = result.bestTranscription.formattedString
                    Task { @MainActor in
                        onFinal(text)
                        self.stopListening()
                    }
                }
            }
            if error != nil {
                Task { @MainActor in self.stopListening() }
            }
        }

        let format = node.outputFormat(forBus: 0)
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            req.append(buffer)
            guard let data = buffer.floatChannelData?[0] else { return }
            let n = Int(buffer.frameLength)
            guard n > 0 else { return }
            var sum: Float = 0
            for i in 0..<n { sum += data[i] * data[i] }
            let rms = sqrt(sum / Float(n))

            let db = 20 * log10(max(rms, 0.000_01))
            let level = Double(min(1, max(0, (db + 50) / 40)))
            Task { @MainActor in self?.onLevel?(level) }
        }

        audioEngine.prepare()
        try? audioEngine.start()
        isListening = true
        liveTranscript = ""
    }

    func stopListening() {
        guard audioEngine.isRunning || isListening else { return }
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        isListening = false
    }
}

extension SpeechManager: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        Task { @MainActor in self.isSpeaking = true }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.isSpeaking = false }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.isSpeaking = false }
    }
}

extension SpeechManager: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            guard self.audioPlayer === player else { return }
            self.isSpeaking = false
            self.audioPlayer = nil
        }
    }
}
