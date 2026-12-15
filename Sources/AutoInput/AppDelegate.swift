import AppKit
import AutoInputCore
import Carbon
import Foundation

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let configStore = ConfigStore()
    private let inputSourceManager = InputSourceManager()
    private let loginItemManager = LoginItemManager()
    private let updateManager = UpdateManager()

    private var config = AutoInputConfig.empty
    private lazy var chromeBridge = ChromeWebsiteBridge { [weak self] event in
        self?.receiveChromeWebsite(event)
    }
    private var chromeWebsite: ChromeWebsiteEvent?
    private var chromeActivationTask: Task<Void, Never>?
    private var inputSourceHistory = ApplicationInputSourceHistory()
    private var inputSources: [InputSourceDescriptor] = []
    private var statusItem: NSStatusItem!
    private var monitor: AppMonitor?
    private var settingsWindowController: SettingsWindowController?
    private var statusMenuPopover: NSPopover?
    private var localDismissMonitor: Any?
    private var globalDismissMonitor: Any?
    private var statusMessage = ""

    func openImportPreviewForCapture(_ archive: ApplicationRuleArchive) {
        openSettings(nil)
        settingsWindowController?.previewRuleImport(archive)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        loadConfig()
        applyAppearance()
        inputSources = inputSourceManager.enabledInputSources()
        seedInitialDefaults()
        setupStatusItem()
        updateManager.startIfConfigured()
        startInputSourceChangeMonitoring()
        updateChromeBridge()
        startMonitoring()

        if !config.hasOpenedSettings {
            config.hasOpenedSettings = true
            saveConfig()
            openRules(nil)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        closeStatusPopovers()
        stopInputSourceChangeMonitoring()
        monitor?.stop()
        chromeActivationTask?.cancel()
        chromeBridge.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            openRules(nil)
        }
        return true
    }

    @objc private func openRules(_ sender: Any?) {
        openWindow(page: .rules)
    }

    @objc private func openSettings(_ sender: Any?) {
        openWindow(page: .settings)
    }

    private func openWindow(page: SettingsWindowController.Page) {
        closeStatusPopovers()
        NSApp.setActivationPolicy(.regular)
        let controller = settingsWindowController ?? SettingsWindowController(
            inputSources: inputSources,
            getConfig: { [weak self] in self?.config ?? .empty },
            onChange: { [weak self] nextConfig in self?.updateConfig(nextConfig) },
            onImportRules: { [weak self] nextConfig in
                guard let self else { throw CocoaError(.userCancelled) }
                try self.configStore.save(nextConfig)
                self.installConfig(nextConfig, save: false)
            },
            runningApplications: { [weak self] in self?.runningApplicationCandidates() ?? [] },
            onAddRunningApplication: { [weak self] application in self?.addRunningApplicationRule(application) },
            onAddApplication: { [weak self] appURL in self?.addApplicationRule(at: appURL) },
            onRefreshInputSources: { [weak self] in self?.refreshInputSources(showStatus: true) },
            getUpdateSettings: { [weak self] in self?.updateManager.state ?? UpdateSettingsState.unavailable },
            onAutomaticUpdateCheckChange: { [weak self] enabled in
                self?.updateManager.setAutomaticallyChecksForUpdates(enabled)
            },
            onAutomaticUpdateDownloadChange: { [weak self] enabled in
                self?.updateManager.setAutomaticallyDownloadsUpdates(enabled)
            },
            onCheckForUpdates: { [weak self] in self?.checkForUpdates(nil) }
        )
        settingsWindowController = controller
        controller.onClose = { [weak self] in
            self?.settingsWindowDidClose()
        }
        controller.statusMessage = statusMessage
        controller.show(page: page)
        controller.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func settingsWindowDidClose() {
        closeStatusPopovers()
        NSApp.setActivationPolicy(.accessory)
    }

    @objc private func applyNow(_ sender: Any?) {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        applyRule(for: app)
    }

    @objc private func checkForUpdates(_ sender: Any?) {
        updateManager.checkForUpdates(sender)
        settingsWindowController?.reload(config: config)
    }

    @objc private func quit(_ sender: Any?) {
        NSApp.terminate(nil)
    }

    private func loadConfig() {
        do {
            config = try configStore.load()
        } catch {
            config = .empty
            statusMessage = backupInvalidConfigMessage(readError: error)
        }
    }

    private func backupInvalidConfigMessage(readError: Error) -> String {
        do {
            let backupURL = try configStore.backupInvalidConfig(suffix: invalidConfigBackupSuffix())
            return "配置读取失败，已备份为 \(backupURL.lastPathComponent)，并使用默认配置。"
        } catch {
            return "配置读取失败，且备份失败：\(error.localizedDescription)。已使用默认配置。原错误：\(readError.localizedDescription)"
        }
    }

    private func invalidConfigBackupSuffix() -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: Date())
    }

    private func saveConfig() {
        do {
            try configStore.save(config)
        } catch {
            statusMessage = "配置保存失败：\(error.localizedDescription)"
            settingsWindowController?.statusMessage = statusMessage
        }
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        applyStatusItemIcon()
        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggleStatusMenu(_:))
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    @objc private func toggleStatusMenu(_ sender: NSStatusBarButton) {
        if statusMenuPopover?.isShown == true {
            closeStatusPopovers()
            return
        }

        showStatusMenu(relativeTo: sender)
    }

    private func showStatusMenu(relativeTo button: NSStatusBarButton) {
        closeStatusPopovers()

        let view = makeStatusMenuView()
        let controller = NSViewController()
        controller.view = view

        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentViewController = controller
        popover.contentSize = view.frame.size
        popover.appearance = SettingsStyle.appearance(for: config.appearanceMode)
        statusMenuPopover = popover
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        startStatusMenuDismissMonitoring()
    }

    private func refreshStatusMenu() {
        guard let popover = statusMenuPopover, popover.isShown,
              let view = popover.contentViewController?.view as? StatusMenuPopoverView else { return }
        let appearance = SettingsStyle.appearance(for: config.appearanceMode)
        if popover.appearance?.name != appearance?.name {
            popover.appearance = appearance
        }
        view.update(model: statusMenuModel)
    }

    private func closeStatusPopovers() {
        statusMenuPopover?.close()
        statusMenuPopover = nil
        stopStatusMenuDismissMonitoring()
    }

    private func startStatusMenuDismissMonitoring() {
        stopStatusMenuDismissMonitoring()

        let popoverWindow = statusMenuPopover?.contentViewController?.view.window
        let statusButton = statusItem.button
        let statusButtonWindow = statusButton?.window

        localDismissMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown]
        ) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown, event.keyCode == 53 {
                Task { @MainActor in
                    self.closeStatusPopovers()
                }
                return nil
            }

            guard event.type != .keyDown else { return event }
            guard event.window != popoverWindow else { return event }

            if let statusButton,
               event.window == statusButtonWindow {
                let location = statusButton.convert(event.locationInWindow, from: nil)
                if statusButton.bounds.contains(location) {
                    return event
                }
            }

            Task { @MainActor in
                self.closeStatusPopovers()
            }
            return event
        }

        globalDismissMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            Task { @MainActor in
                self?.closeStatusPopovers()
            }
        }
    }

    private func stopStatusMenuDismissMonitoring() {
        if let localDismissMonitor {
            NSEvent.removeMonitor(localDismissMonitor)
            self.localDismissMonitor = nil
        }

        if let globalDismissMonitor {
            NSEvent.removeMonitor(globalDismissMonitor)
            self.globalDismissMonitor = nil
        }
    }

    private var statusMenuModel: StatusMenuModel {
        StatusMenuModel(
            isEnabled: config.isEnabled,
            defaultInputSourceName: config.defaultInputSourceName ?? "不切换",
            accentColor: config.accentColor
        )
    }

    private func makeStatusMenuView() -> StatusMenuPopoverView {
        StatusMenuPopoverView(
            model: statusMenuModel,
            onEnabledChange: { [weak self] enabled in
                self?.setServiceEnabled(enabled)
            },
            onAddCurrentApplication: { [weak self] in
                self?.addFrontmostApplicationRule()
            },
            onRefreshInputSources: { [weak self] in
                self?.refreshInputSources(showStatus: true)
            },
            onCheckForUpdates: { [weak self] in
                self?.closeStatusPopovers()
                self?.checkForUpdates(nil)
            },
            onOpenRules: { [weak self] in
                self?.closeStatusPopovers()
                self?.openRules(nil)
            },
            onOpenSettings: { [weak self] in
                self?.closeStatusPopovers()
                self?.openSettings(nil)
            },
            onQuit: { [weak self] in
                self?.quit(nil)
            }
        )
    }

    private func setServiceEnabled(_ enabled: Bool) {
        guard config.isEnabled != enabled else { return }
        config.isEnabled = enabled
        updateChromeBridge()
        saveConfig()
        refreshStatusMenu()
        settingsWindowController?.reload(config: config)
    }

    private func startMonitoring() {
        let monitor = AppMonitor { [weak self] app in
            self?.handleActivation(app)
        }
        self.monitor = monitor
        monitor.start()
    }

    private func startInputSourceChangeMonitoring() {
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(selectedInputSourceDidChange),
            name: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(inputSourcesDidChange),
            name: Notification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String),
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
    }

    private func stopInputSourceChangeMonitoring() {
        DistributedNotificationCenter.default().removeObserver(
            self,
            name: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil
        )
        DistributedNotificationCenter.default().removeObserver(
            self,
            name: Notification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String),
            object: nil
        )
    }

    @objc private func selectedInputSourceDidChange() {
        recordCurrentInputSource()
    }

    private func recordCurrentInputSource() {
        guard config.isEnabled,
              let frontmost = NSWorkspace.shared.frontmostApplication,
              websiteTarget(for: frontmost) == nil,
              config.rules.contains(where: { $0.bundleID == frontmost.bundleIdentifier && $0.mode == .rememberLast }),
              let id = inputSourceManager.currentInputSourceID(),
              inputSources.contains(where: { $0.id == id }),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == frontmost.processIdentifier else { return }

        inputSourceHistory.record(id, frontmostProcessID: frontmost.processIdentifier, config: config)
    }

    @objc private func inputSourcesDidChange() {
        refreshInputSources(showStatus: false)
    }

    private func refreshInputSources(showStatus: Bool) {
        inputSources = inputSourceManager.enabledInputSources()
        inputSourceHistory.discardUnavailableSources(availableIDs: Set(inputSources.map(\.id)))
        settingsWindowController?.reloadInputSources(inputSources)
        refreshStatusMenu()

        if showStatus {
            statusMessage = "已刷新输入法列表。"
            settingsWindowController?.statusMessage = statusMessage
        }
    }

    private func updateChromeBridge() {
        if config.isEnabled, config.chromeWebsiteRulesEnabled, !config.chromeWebsiteRules.isEmpty {
            if !chromeBridge.start() {
                statusMessage = "无法启动 Chrome 网站规则连接，仍使用应用规则。"
            }
        } else {
            chromeActivationTask?.cancel()
            chromeActivationTask = nil
            chromeWebsite = nil
            chromeBridge.stop()
        }
    }

    private func receiveChromeWebsite(_ event: ChromeWebsiteEvent) {
        let age = Date().timeIntervalSince1970 * 1000 - event.sampledAt
        guard config.isEnabled, config.chromeWebsiteRulesEnabled, (0...1500).contains(age),
              let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier == AutoInputConfig.chromeBundleID else { return }
        if let current = chromeWebsite, event.sampledAt <= current.sampledAt { return }

        let shouldApply = chromeWebsite == nil || chromeWebsite?.domain != event.domain
        chromeWebsite = event
        chromeActivationTask?.cancel()
        chromeActivationTask = nil
        if shouldApply { applyActivationRule(for: app) }
    }

    private func handleActivation(_ app: NSRunningApplication) {
        chromeActivationTask?.cancel()
        chromeActivationTask = nil
        guard app.bundleIdentifier == AutoInputConfig.chromeBundleID,
              config.isEnabled, config.chromeWebsiteRulesEnabled, !config.chromeWebsiteRules.isEmpty else {
            chromeWebsite = nil
            applyActivationRule(for: app)
            return
        }

        if chromeWebsite != nil {
            // Chrome's focus event already arrived and handled this activation.
            return
        }

        chromeActivationTask = Task { @MainActor [weak self] in
            // Give Chrome's focus event time to arrive before using the application fallback.
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            guard let self, NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else { return }
            self.chromeActivationTask = nil
            self.applyActivationRule(for: app)
        }
    }

    private func applyActivationRule(for app: NSRunningApplication) {
        applyRule(for: app)
        inputSourceHistory.activate(bundleID: app.bundleIdentifier, processID: app.processIdentifier)
        recordCurrentInputSource()
    }

    private func websiteTarget(for app: NSRunningApplication) -> TargetInputSource? {
        guard let target = config.websiteTarget(for: chromeWebsite?.domain, bundleID: app.bundleIdentifier),
              inputSources.contains(where: { $0.id == target.id }) else { return nil }
        return target
    }

    private func applyRule(for app: NSRunningApplication) {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else { return }
        if let target = websiteTarget(for: app), inputSourceManager.selectInputSource(id: target.id) {
            statusMessage = ""
            return
        }

        let rememberedID = inputSourceHistory.inputSourceID(for: app.bundleIdentifier)
        guard let target = config.targetInputSource(for: app.bundleIdentifier, rememberedInputSourceID: rememberedID) else {
            return
        }
        if inputSourceManager.selectInputSource(id: target.id, forceEnglishPunctuation: target.forceEnglishPunctuation) {
            statusMessage = ""
            return
        }

        if target.id == rememberedID {
            // An input source may disappear before the enabled-sources notification arrives.
            refreshInputSources(showStatus: false)
            if inputSourceHistory.inputSourceID(for: app.bundleIdentifier) == nil {
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier,
                      let fallback = config.targetInputSource(for: app.bundleIdentifier) else { return }
                if fallback.id != target.id, inputSourceManager.selectInputSource(id: fallback.id) {
                    statusMessage = ""
                } else {
                    showInputSourceError(fallback.id)
                }
                return
            }
        }

        showInputSourceError(target.id)
    }

    private func showInputSourceError(_ id: String) {
        statusMessage = "未能切换到输入法：\(id)"
        settingsWindowController?.statusMessage = statusMessage
    }

    private func updateConfig(_ nextConfig: AutoInputConfig) {
        let previousConfig = config
        if previousConfig.launchAtLogin != nextConfig.launchAtLogin {
            do {
                try loginItemManager.setEnabled(nextConfig.launchAtLogin)
            } catch {
                config = previousConfig
                statusMessage = "开机自启动设置失败：\(error.localizedDescription)"
                settingsWindowController?.statusMessage = statusMessage
                settingsWindowController?.reload(config: config)
                refreshStatusMenu()
                return
            }
        }

        installConfig(nextConfig, save: true)
    }

    private func installConfig(_ nextConfig: AutoInputConfig, save: Bool) {
        config = nextConfig
        updateChromeBridge()
        inputSourceHistory.discardInactiveRules(in: config)
        applyAppearance()
        applyStatusItemIcon()
        if save { saveConfig() }
        refreshStatusMenu()
        settingsWindowController?.reload(config: config)
    }

    private func applyAppearance() {
        let appearance = SettingsStyle.appearance(for: config.appearanceMode)
        if NSApp.appearance?.name != appearance?.name {
            NSApp.appearance = appearance
        }
    }

    private func applyStatusItemIcon() {
        guard let button = statusItem?.button else { return }
        button.title = ""
        button.image = nil

        switch config.statusBarIcon {
        case .keyboard:
            button.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "AutoInput")
            button.image?.isTemplate = true
        case .sparkles:
            button.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "AutoInput")
            button.image?.isTemplate = true
        case .text:
            button.title = "AI"
            button.font = .systemFont(ofSize: 12, weight: .semibold)
        }
    }

    private func addApplicationRule(at appURL: URL) {
        guard appURL.pathExtension == "app" else {
            statusMessage = "请选择一个 .app 应用。"
            settingsWindowController?.statusMessage = statusMessage
            return
        }

        guard let bundle = Bundle(url: appURL),
              let bundleID = bundle.bundleIdentifier else {
            statusMessage = "这个应用没有 bundle id，无法添加。"
            settingsWindowController?.statusMessage = statusMessage
            return
        }

        let appName = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? appURL.deletingPathExtension().lastPathComponent

        addRule(bundleID: bundleID, appName: appName, forceEnglishPunctuation: false)
    }

    private func runningApplicationCandidates() -> [RunningApplicationCandidate] {
        let rawApplications = NSWorkspace.shared.runningApplications.map { application in
            let bundle = application.bundleURL.flatMap { Bundle(url: $0) }
            let bundleName = bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                ?? bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String

            return RunningApplicationCandidate.RawApplication(
                bundleID: application.bundleIdentifier,
                localizedName: application.localizedName,
                bundleName: bundleName,
                bundlePath: application.bundleURL?.path,
                isRegularApplication: application.activationPolicy == .regular
            )
        }

        return RunningApplicationCandidate.candidates(
            from: rawApplications,
            excludingBundleID: Bundle.main.bundleIdentifier
        )
    }

    private func addRunningApplicationRule(_ application: RunningApplicationCandidate) {
        addRule(
            bundleID: application.bundleID,
            appName: application.appName,
            forceEnglishPunctuation: false
        )
    }

    private func addFrontmostApplicationRule() {
        guard let application = frontmostApplicationCandidate() else {
            statusMessage = "没有可添加的当前应用。"
            settingsWindowController?.statusMessage = statusMessage
            refreshStatusMenu()
            return
        }

        addRunningApplicationRule(application)
        refreshStatusMenu()
    }

    private func frontmostApplicationCandidate() -> RunningApplicationCandidate? {
        guard let application = NSWorkspace.shared.frontmostApplication else { return nil }
        let bundle = application.bundleURL.flatMap { Bundle(url: $0) }
        let bundleName = bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String

        return RunningApplicationCandidate.candidates(
            from: [
                RunningApplicationCandidate.RawApplication(
                    bundleID: application.bundleIdentifier,
                    localizedName: application.localizedName,
                    bundleName: bundleName,
                    bundlePath: application.bundleURL?.path,
                    isRegularApplication: application.activationPolicy == .regular
                )
            ],
            excludingBundleID: Bundle.main.bundleIdentifier
        ).first
    }

    private func addRule(bundleID: String, appName: String, forceEnglishPunctuation: Bool) {
        if let index = config.rules.firstIndex(where: { $0.bundleID == bundleID }) {
            config.rules[index].appName = appName
            statusMessage = "已更新：\(appName)"
            saveConfig()
            settingsWindowController?.statusMessage = statusMessage
            settingsWindowController?.selectRule(bundleID: bundleID)
            settingsWindowController?.reload(config: config)
            return
        }

        let fallback = inputSources.first { $0.id == config.defaultInputSourceID }
            ?? inputSourceManager.preferredEnglishSource(from: inputSources)
            ?? inputSources.first

        guard let source = fallback else {
            statusMessage = "没有找到可用输入法。"
            settingsWindowController?.statusMessage = statusMessage
            return
        }

        config.upsertRule(AppInputRule(
            bundleID: bundleID,
            appName: appName,
            inputSourceID: source.id,
            inputSourceName: source.name,
            forceEnglishPunctuation: forceEnglishPunctuation
        ))
        statusMessage = "已添加：\(appName)"
        saveConfig()
        settingsWindowController?.statusMessage = statusMessage
        settingsWindowController?.selectRule(bundleID: bundleID)
        settingsWindowController?.reload(config: config)
        refreshStatusMenu()
    }

    private func seedInitialDefaults() {
        guard let english = inputSourceManager.preferredEnglishSource(from: inputSources) else { return }
        if config.defaultInputSourceID == nil {
            config.defaultInputSourceID = english.id
            config.defaultInputSourceName = english.name
        }

        let developerApps: [(String, String)] = [
            ("com.apple.Terminal", "Terminal"),
            ("com.googlecode.iterm2", "iTerm2"),
            ("com.microsoft.VSCode", "Code"),
            ("com.todesktop.230313mzl4w4u92", "Cursor")
        ]

        for (bundleID, fallbackName) in developerApps {
            guard !config.rules.contains(where: { $0.bundleID == bundleID }) else { continue }
            guard NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil else { continue }
            config.rules.append(AppInputRule(
                bundleID: bundleID,
                appName: fallbackName,
                inputSourceID: english.id,
                inputSourceName: english.name,
                forceEnglishPunctuation: true
            ))
        }

        saveConfig()
    }
}
