import AppKit
import Foundation

enum Route {
    case chat
    case done(String)
    case agent
}

@MainActor
enum QuickActions {
    static func looksLikeAction(_ text: String) -> Bool {
        let t = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let starts = ["open ", "launch ", "start ", "quit ", "close ", "play ", "pause", "resume", "skip", "next song",
                      "previous song", "turn ", "set ", "mute", "unmute", "go to ", "search ", "google ", "look up ",
                      "send ", "email ", "message ", "text ", "create ", "make a ", "make me a ", "add ", "remind ",
                      "schedule ", "move ", "rename ", "delete ", "find my ", "find the file", "type ", "click ",
                      "download ", "install ", "empty ", "organize ", "organise ", "write a note", "take a note",
                      "new note", "new email", "reply ", "copy ", "paste ", "save ", "show me my ", "check my "]
        let polite = ["please ", "can you ", "could you ", "would you ", "hey ", "ok ", "okay "]
        var s = t
        for p in polite where s.hasPrefix(p) { s.removeFirst(p.count) }
        if starts.contains(where: { s.hasPrefix($0) }) { return true }
        return [" on my mac", " in safari", " in chrome", " in finder", " in notes", " in mail", " in music",
                " in spotify", " in calendar", " in reminders", " in messages", " volume"].contains { s.contains($0) }
    }

    private static let planner = """
    You turn a request into one action for a Mac. Reply with JSON only: {"action": "...", "target": "..."}.
    Actions:
    - "open_app": open an app. target = the app's name, like "Safari" or "Calculator".
    - "quit_app": quit an app. target = the app's name.
    - "open_url": open a website. target = the full URL.
    - "web_search": search the web. target = the search words.
    - "volume": target = a number 0 to 100, or "up", "down", "mute", "unmute".
    - "media": target = "play", "pause", "next" or "previous".
    - "agent": anything else that must be done on the Mac, or needs more than one step: writing notes or emails, files, settings, typing or clicking in an app, reminders, calendar.
    - "chat": a question or conversation where nothing needs doing on the Mac.
    """

    static func route(_ text: String) async -> Route {
        guard let plan = try? await OllamaClient.json(model: ModelCatalog.text, system: planner, prompt: text),
              let action = plan["action"] as? String else { return .chat }
        let target = (plan["target"] as? String ?? (plan["target"].map { "\($0)" } ?? "")).trimmingCharacters(in: .whitespaces)
        DebugLog.log("plan: \(action) \"\(target)\"")
        switch action {
        case "agent": return .agent
        case "chat": return .chat
        default:
            if let summary = perform(action, target) { return .done(summary) }

            return .agent
        }
    }

    private static func perform(_ action: String, _ target: String) -> String? {
        switch action {
        case "open_app":
            guard let url = appURL(named: target) else { return nil }
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            return "Opened \(url.deletingPathExtension().lastPathComponent)."
        case "quit_app":
            let apps = NSWorkspace.shared.runningApplications.filter {
                $0.localizedName?.compare(target, options: .caseInsensitive) == .orderedSame
            }
            guard !apps.isEmpty else { return "\(target) isn't open." }
            apps.forEach { $0.terminate() }
            return "Quit \(apps[0].localizedName ?? target)."
        case "open_url":
            let raw = target.contains("://") ? target : "https://" + target
            guard let url = URL(string: raw), url.host != nil else { return nil }
            NSWorkspace.shared.open(url)
            return "Opened \(url.host ?? raw)."
        case "web_search":
            guard !target.isEmpty,
                  let q = target.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                  let url = URL(string: "https://duckduckgo.com/?q=\(q)") else { return nil }
            NSWorkspace.shared.open(url)
            return "Searched the web for \"\(target)\"."
        case "volume":
            return volume(target)
        case "media":
            return media(target)
        default:
            return nil
        }
    }

    static func appURL(named name: String) -> URL? {
        let wanted = name.lowercased().replacingOccurrences(of: ".app", with: "").trimmingCharacters(in: .whitespaces)
        guard !wanted.isEmpty else { return nil }
        let dirs = ["/Applications", "/System/Applications", "/System/Applications/Utilities",
                    "/Applications/Utilities", NSHomeDirectory() + "/Applications"]
        var all: [URL] = []
        for d in dirs {
            let items = (try? FileManager.default.contentsOfDirectory(atPath: d)) ?? []
            all += items.filter { $0.hasSuffix(".app") }.map { URL(fileURLWithPath: d).appendingPathComponent($0) }
        }
        let base = { (u: URL) in u.deletingPathExtension().lastPathComponent.lowercased() }
        return all.first { base($0) == wanted }
            ?? all.first { base($0).hasSuffix(" " + wanted) || base($0).hasPrefix(wanted + " ") }
            ?? all.first { base($0).contains(wanted) }
    }

    @discardableResult
    private static func applescript(_ source: String) -> String? {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error { DebugLog.log("applescript: \(error)") }
        return error == nil ? (result?.stringValue ?? "") : nil
    }

    private static func volume(_ target: String) -> String? {
        let t = target.lowercased()
        if t == "mute" { applescript("set volume with output muted"); return "Muted." }
        if t == "unmute" { applescript("set volume without output muted"); return "Unmuted." }
        let current = Int(applescript("output volume of (get volume settings)") ?? "") ?? 50
        let level: Int
        if t == "up" { level = min(100, current + 15) }
        else if t == "down" { level = max(0, current - 15) }
        else if let n = Int(t.filter(\.isNumber)) { level = min(100, max(0, n)) }
        else { return nil }
        applescript("set volume without output muted\nset volume output volume \(level)")
        return "Volume set to \(level)%."
    }

    private static func media(_ target: String) -> String? {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let app = running.contains("com.spotify.client") ? "Spotify" : "Music"
        let command: String
        switch target.lowercased() {
        case "play": command = "play"
        case "pause": command = "pause"
        case "next": command = "next track"
        case "previous": command = "previous track"
        default: return nil
        }
        guard applescript("tell application \"\(app)\" to \(command)") != nil else { return nil }
        let verb = ["play": "Playing", "pause": "Paused", "next track": "Skipped to the next track", "previous track": "Back to the previous track"][command] ?? "Done"
        return "\(verb) in \(app)."
    }
}
