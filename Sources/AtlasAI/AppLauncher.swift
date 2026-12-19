import AppKit

enum AppLauncher {
    static func launch(named name: String) -> Bool {
        let workspace = NSWorkspace.shared
        let candidates = [name, name.capitalized]

        for candidate in candidates {
            if let url = workspace.urlForApplication(withBundleIdentifier: "com.apple.\(candidate)") {
                workspace.openApplication(at: url, configuration: .init())
                return true
            }
        }

        let searchPaths = ["/Applications", "/System/Applications", "/System/Applications/Utilities"]
        for path in searchPaths {
            guard let items = try? FileManager.default.contentsOfDirectory(atPath: path) else { continue }
            for item in items where item.hasSuffix(".app") {
                let base = item.replacingOccurrences(of: ".app", with: "")
                if base.lowercased().contains(name.lowercased()) {
                    let url = URL(fileURLWithPath: path).appendingPathComponent(item)
                    workspace.openApplication(at: url, configuration: .init())
                    return true
                }
            }
        }
        return false
    }
}
