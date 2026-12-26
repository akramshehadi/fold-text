import AppKit

let delegate = AppDelegate(options: LaunchOptions(arguments: CommandLine.arguments))
let app = NSApplication.shared
app.delegate = delegate
app.run()
