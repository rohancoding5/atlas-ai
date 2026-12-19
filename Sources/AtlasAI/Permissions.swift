import AppKit
import AVFoundation
import Speech

enum PermissionState {
    case granted, notDetermined, denied

    var isGranted: Bool { self == .granted }
}

enum Permissions {
    static var microphone: PermissionState {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return .granted
        case .notDetermined: return .notDetermined
        default: return .denied
        }
    }

    static var speech: PermissionState {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: return .granted
        case .notDetermined: return .notDetermined
        default: return .denied
        }
    }

    static var voice: PermissionState {
        if microphone == .granted && speech == .granted { return .granted }
        if microphone == .denied || speech == .denied { return .denied }
        return .notDetermined
    }

    static var screen: PermissionState { ScreenCapture.hasPermission ? .granted : .notDetermined }

    static func requestVoice(completion: @escaping (Bool) -> Void) {
        SFSpeechRecognizer.requestAuthorization { speechStatus in
            AVCaptureDevice.requestAccess(for: .audio) { micGranted in
                DispatchQueue.main.async {
                    completion(speechStatus == .authorized && micGranted)
                }
            }
        }
    }

    static func openVoiceSettings() {
        open("Privacy_Microphone")
    }

    private static func open(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}
