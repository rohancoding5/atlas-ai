import AppKit

let app = NSApplication.shared
var delegate: AppDelegate!

MainActor.assumeIsolated {
    let args = CommandLine.arguments
    if let flag = args.firstIndex(of: "--export-icon"), args.indices.contains(flag + 1) {
        AppLogo.exportIconSet(to: URL(fileURLWithPath: args[flag + 1]))
        exit(0)
    }

    delegate = AppDelegate()
    app.delegate = delegate
}
app.run()
