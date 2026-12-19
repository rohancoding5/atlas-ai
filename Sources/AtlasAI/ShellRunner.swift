import Foundation

enum ShellRunner {
    static func run(_ command: String, completion: @escaping (String) -> Void) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-lc", command]
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        DebugLog.log("ShellRunner running: \(command)")
        do {
            try process.run()
        } catch {
            DebugLog.log("ShellRunner failed to launch: \(error)")
            completion("Couldn't run that: \(error.localizedDescription)")
            return
        }

        DispatchQueue.global(qos: .userInitiated).async {
            process.waitUntilExit()
            let outData = stdout.fileHandleForReading.readDataToEndOfFile()
            let errData = stderr.fileHandleForReading.readDataToEndOfFile()
            let out = String(data: outData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let err = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            DebugLog.log("ShellRunner exit=\(process.terminationStatus) stdout=\(out.prefix(200)) stderr=\(err.prefix(200))")

            let summary: String
            if process.terminationStatus != 0 {
                summary = err.isEmpty ? "That command failed." : "That failed: \(err.prefix(200))"
            } else if out.isEmpty {
                summary = "Done."
            } else {
                summary = String(out.prefix(400))
            }
            Task { @MainActor in completion(summary) }
        }
    }
}
