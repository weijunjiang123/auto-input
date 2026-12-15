import AppKit
import AutoInputCore

if CommandLine.arguments.dropFirst().first == "--chrome-native-messaging" {
    exit(ChromeWebsiteBridge.runNativeHost(origin: CommandLine.arguments.dropFirst(2).first) ? 0 : 1)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
if let screenshotPath = ProcessInfo.processInfo.environment["AUTOINPUT_SCREENSHOT"] {
    let manager = InputSourceManager()
    let source = manager.enabledInputSources().first!
    let store = ConfigStore()
    var local = try store.load()
    local.rules = [
        AppInputRule(bundleID: "com.apple.Terminal", appName: "终端", inputSourceID: source.id,
                     inputSourceName: source.name, forceEnglishPunctuation: false)
    ]
    local.setDefaultInputSource(source)
    local.hasOpenedSettings = true
    try store.save(local)
    var incoming = local
    incoming.rules[0].forceEnglishPunctuation = true
    incoming.rules.append(
        AppInputRule(bundleID: "com.apple.Notes", appName: "备忘录", inputSourceID: source.id,
                     inputSourceName: source.name, forceEnglishPunctuation: false)
    )
    incoming.rules.append(
        AppInputRule(bundleID: "com.example.Chat", appName: "聊天", inputSourceID: "sample.missing",
                     inputSourceName: "简体拼音", forceEnglishPunctuation: false)
    )
    let archive = ApplicationRuleArchive(config: incoming)
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
        delegate.openImportPreviewForCapture(archive)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
        guard let view = NSApp.windows.first(where: { $0.sheetParent != nil && $0.isVisible })?.contentView else {
            fatalError("Import preview sheet did not open")
        }
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            fatalError("Could not capture the import preview")
        }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: screenshotPath))

        func button(in view: NSView, named title: String) -> NSButton? {
            if let button = view as? NSButton, button.title == title { return button }
            for child in view.subviews {
                if let button = button(in: child, named: title) { return button }
            }
            return nil
        }
        let cancel = screenshotPath.contains("-dark.")
        guard let action = button(in: view, named: cancel ? "取消" : "导入选定规则") else {
            fatalError("Import preview action missing")
        }
        action.performClick(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let saved = try! store.load()
            precondition(saved.rules.count == (cancel ? 1 : 2), "Unexpected saved rule count")
            precondition(saved.rules.first?.forceEnglishPunctuation == false, "Conflict should keep the local rule")
            NSApp.terminate(nil)
        }
    }
}
app.run()
