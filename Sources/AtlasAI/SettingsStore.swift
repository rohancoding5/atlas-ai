import Foundation
import Combine

@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    static let availableKokoroVoices = [
        "am_adam", "am_echo", "am_eric", "am_fenrir",
        "am_liam", "am_michael", "am_onyx", "am_puck", "am_santa"
    ]

    @Published var kokoroVoice: String {
        didSet { UserDefaults.standard.set(kokoroVoice, forKey: Keys.kokoroVoice) }
    }

    @Published var shellCommandsEnabled: Bool {
        didSet { UserDefaults.standard.set(shellCommandsEnabled, forKey: Keys.shellCommandsEnabled) }
    }

    @Published var wakeWordCommandTimeout: Double {
        didSet { UserDefaults.standard.set(wakeWordCommandTimeout, forKey: Keys.wakeWordCommandTimeout) }
    }

    @Published var speechVolume: Double {
        didSet { UserDefaults.standard.set(speechVolume, forKey: Keys.speechVolume) }
    }

    private enum Keys {
        static let kokoroVoice = "settings.kokoroVoice"
        static let shellCommandsEnabled = "settings.shellCommandsEnabled"
        static let wakeWordCommandTimeout = "settings.wakeWordCommandTimeout"
        static let speechVolume = "settings.speechVolume"
    }

    private init() {
        let defaults = UserDefaults.standard
        kokoroVoice = defaults.string(forKey: Keys.kokoroVoice) ?? "am_michael"
        shellCommandsEnabled = defaults.object(forKey: Keys.shellCommandsEnabled) as? Bool ?? true
        let timeout = defaults.double(forKey: Keys.wakeWordCommandTimeout)
        wakeWordCommandTimeout = timeout > 0 ? timeout : 7.0
        speechVolume = defaults.object(forKey: Keys.speechVolume) as? Double ?? 1.0
    }
}
