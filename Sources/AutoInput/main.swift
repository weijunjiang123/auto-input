import AppKit
import AutoInputCore

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
if let screenshotPath = ProcessInfo.processInfo.environment["AUTOINPUT_SCREENSHOT"] {
    let store = AutoInputCore.ConfigStore()
    var config = try store.load()
    if let source = InputSourceManager().enabledInputSources().first {
        config.setDefaultInputSource(source)
        for index in config.rules.indices {
            config.rules[index].inputSourceID = source.id
            config.rules[index].inputSourceName = source.name
        }
    } else {
        config.setDefaultInputSource(nil)
        config.rules.removeAll { !$0.keepsCurrentInputSource }
    }
    try store.save(config)
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
        guard let view = NSApp.windows.first(where: { $0.title == "AutoInput" && $0.isVisible })?.contentView else {
            fatalError("The AutoInput rules window did not open")
        }
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            fatalError("Could not capture the AutoInput rules window")
        }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            fatalError("Could not encode the screenshot")
        }
        try! png.write(to: URL(fileURLWithPath: screenshotPath))
        NSApp.terminate(nil)
    }
}
app.run()
