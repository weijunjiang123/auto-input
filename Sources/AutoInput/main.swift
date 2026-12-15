import AppKit

if CommandLine.arguments.dropFirst().first == "--chrome-native-messaging" {
    exit(ChromeWebsiteBridge.runNativeHost(origin: CommandLine.arguments.dropFirst(2).first) ? 0 : 1)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
