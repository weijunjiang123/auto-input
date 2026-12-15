import AppKit
import AutoInputCore

if CommandLine.arguments.dropFirst().first == "--chrome-native-messaging" {
    exit(ChromeWebsiteBridge.runNativeHost(origin: CommandLine.arguments.dropFirst(2).first) ? 0 : 1)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
if let screenshotPath = ProcessInfo.processInfo.environment["AUTOINPUT_SCREENSHOT"] {
    let store = ConfigStore()
    var config = try store.load()
    config.chromeWebsiteRulesEnabled = true
    config.chromeWebsiteRules = [WebsiteInputRule(domain: "github.com", inputSourceID: "abc", inputSourceName: "ABC")!]
    config.setDefaultInputSource(nil)
    config.hasOpenedSettings = true
    try store.save(config)
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
        NSApp.sendAction(NSSelectorFromString("openSettings:"), to: delegate, from: nil)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
        guard let window = NSApp.windows.first(where: { $0.title == "AutoInput" && $0.isVisible }),
              let view = window.contentView else { fatalError("Settings window did not open") }
        if screenshotPath.contains("compact") {
            window.setContentSize(NSSize(width: 704, height: 430))
        }
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            fatalError("Could not capture settings")
        }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: screenshotPath))
        NSApp.terminate(nil)
    }
}
app.run()
