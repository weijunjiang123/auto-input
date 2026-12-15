import AppKit
import AutoInputCore
import Foundation
import UniformTypeIdentifiers

@MainActor
final class SettingsWindowController: NSWindowController, NSSearchFieldDelegate, NSWindowDelegate {
    private typealias Style = SettingsStyle

    enum Page {
        case rules
        case settings
    }

    private var inputSources: [InputSourceDescriptor]
    private let getConfig: () -> AutoInputConfig
    private let onChange: (AutoInputConfig) -> Void
    private let onImportRules: (AutoInputConfig) throws -> Void
    private let runningApplications: () -> [RunningApplicationCandidate]
    private let onAddRunningApplication: (RunningApplicationCandidate) -> Void
    private let onAddApplication: (URL) -> Void
    private let onRefreshInputSources: () -> Void
    private let getUpdateSettings: () -> UpdateSettingsState
    private let onAutomaticUpdateCheckChange: (Bool) -> Void
    private let onAutomaticUpdateDownloadChange: (Bool) -> Void
    private let onCheckForUpdates: () -> Void

    private enum Layout {
        static let windowWidth: CGFloat = 856
        static let windowHeight: CGFloat = 620
        static let windowMinWidth: CGFloat = 704
        static let windowMinHeight: CGFloat = 430
        static let sidebarWidth: CGFloat = 176
        static let contentInset: CGFloat = 24
    }

    private let rootStack = NSStackView()
    private let rulesNavigation = SettingsNavigationButton(title: "应用规则", symbolName: "list.bullet.rectangle")
    private let settingsNavigation = SettingsNavigationButton(title: "设置", symbolName: "gearshape")
    private let sidebarIcon = NSImageView()
    private var statusBar: NSView?
    private let defaultPopup = NSPopUpButton()
    private let enabledSwitch = AccentSwitchControl()
    private let enabledBadge = BadgeView()
    private let rowsStack = NSStackView()
    private let searchField = NSSearchField()
    private let appearancePopup = NSPopUpButton()
    private let accentPopup = NSPopUpButton()
    private let densityPopup = NSPopUpButton()
    private let statusIconPopup = NSPopUpButton()
    private let chromeWebsiteSwitch = AccentSwitchControl()
    private let chromeRuleCount = SettingsViewFactory.label("", size: 12, color: SettingsStyle.secondaryText)
    private let launchAtLoginSwitch = AccentSwitchControl()
    private let automaticUpdateCheckSwitch = AccentSwitchControl()
    private let automaticUpdateDownloadSwitch = AccentSwitchControl()
    private let currentVersionLabel = NSTextField(labelWithString: "")
    private let countLabel = NSTextField(labelWithString: "")
    private let statusLabel = NSTextField(labelWithString: "")
    private let removeButton = NSButton(title: "", target: nil, action: nil)
    private var checkForUpdatesButton: NSButton?
    private var addApplicationPopover: NSPopover?
    private var settingsRows: [SettingsRowView] = []

    private var selectedBundleID: String?
    private var shouldRevealSelection = false
    private var config: AutoInputConfig
    private var searchQuery = ""
    private var page: Page = .rules
    var onClose: (() -> Void)?

    private var visibleRules: [AppInputRule] {
        config.rules.filter { $0.matchesSearch(searchQuery) }
    }

    var statusMessage: String = "" {
        didSet {
            updateStatus()
        }
    }

    init(
        inputSources: [InputSourceDescriptor],
        getConfig: @escaping () -> AutoInputConfig,
        onChange: @escaping (AutoInputConfig) -> Void,
        onImportRules: @escaping (AutoInputConfig) throws -> Void,
        runningApplications: @escaping () -> [RunningApplicationCandidate],
        onAddRunningApplication: @escaping (RunningApplicationCandidate) -> Void,
        onAddApplication: @escaping (URL) -> Void,
        onRefreshInputSources: @escaping () -> Void,
        getUpdateSettings: @escaping () -> UpdateSettingsState,
        onAutomaticUpdateCheckChange: @escaping (Bool) -> Void,
        onAutomaticUpdateDownloadChange: @escaping (Bool) -> Void,
        onCheckForUpdates: @escaping () -> Void
    ) {
        self.inputSources = inputSources
        self.getConfig = getConfig
        self.onChange = onChange
        self.onImportRules = onImportRules
        self.runningApplications = runningApplications
        self.onAddRunningApplication = onAddRunningApplication
        self.onAddApplication = onAddApplication
        self.onRefreshInputSources = onRefreshInputSources
        self.getUpdateSettings = getUpdateSettings
        self.onAutomaticUpdateCheckChange = onAutomaticUpdateCheckChange
        self.onAutomaticUpdateDownloadChange = onAutomaticUpdateDownloadChange
        self.onCheckForUpdates = onCheckForUpdates
        self.config = getConfig()

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: Layout.windowWidth, height: Layout.windowHeight),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "AutoInput"
        window.minSize = NSSize(width: Layout.windowMinWidth, height: Layout.windowMinHeight)
        window.center()

        super.init(window: window)
        window.delegate = self
        buildUI()
        reload(config: config)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func windowWillClose(_ notification: Notification) {
        onClose?()
    }

    func show(page: Page) {
        guard self.page != page else {
            reload(config: getConfig())
            return
        }

        addApplicationPopover?.close()
        self.page = page
        rebuildPage()
        reload(config: getConfig())
    }

    func reload(config: AutoInputConfig) {
        self.config = config
        applyAppearance()

        if let selectedBundleID,
           !config.rules.contains(where: { $0.bundleID == selectedBundleID }) {
            self.selectedBundleID = visibleRules.first?.bundleID
        } else if selectedBundleID == nil {
            selectedBundleID = visibleRules.first?.bundleID
        }

        let accentColor = Style.accentColor(for: config.accentColor)
        enabledSwitch.isOn = config.isEnabled
        enabledSwitch.accentColor = accentColor
        enabledBadge.setEnabled(config.isEnabled)
        updateNavigation(accentColor: accentColor)
        chromeWebsiteSwitch.isOn = config.chromeWebsiteRulesEnabled
        chromeWebsiteSwitch.accentColor = accentColor
        chromeRuleCount.stringValue = "\(config.chromeWebsiteRules.count) 条规则"
        launchAtLoginSwitch.isOn = config.launchAtLogin
        launchAtLoginSwitch.accentColor = accentColor
        automaticUpdateCheckSwitch.accentColor = accentColor
        automaticUpdateDownloadSwitch.accentColor = accentColor
        for row in settingsRows {
            row.updateAccentColor(accentColor)
        }
        updateRuleSelection()
        reloadAppearancePopup()
        reloadAccentPopup()
        reloadDensityPopup()
        reloadStatusIconPopup()
        reloadDefaultPopup()
        reloadUpdateControls()
        if page == .rules {
            rebuildRows()
            updateCount()
        }
        updateStatus()
    }

    func selectRule(bundleID: String) {
        selectedBundleID = bundleID
        shouldRevealSelection = true
        searchQuery = ""
        searchField.stringValue = ""
    }

    func reloadInputSources(_ inputSources: [InputSourceDescriptor]) {
        self.inputSources = inputSources
        reload(config: config)
    }

    func controlTextDidChange(_ notification: Notification) {
        searchQuery = searchField.stringValue
        if let selectedBundleID,
           !visibleRules.contains(where: { $0.bundleID == selectedBundleID }) {
            self.selectedBundleID = visibleRules.first?.bundleID
        }
        reload(config: config)
    }

    private func buildUI() {
        guard let window, let previousContent = window.contentView else { return }
        applyAppearance()
        let contentView = SettingsSurfaceView(.window, frame: previousContent.frame)
        window.contentView = contentView

        let sidebar = makeSidebar()
        let divider = NSBox()
        divider.boxType = .separator
        divider.translatesAutoresizingMaskIntoConstraints = false

        rootStack.orientation = .vertical
        rootStack.alignment = .leading
        rootStack.spacing = 14
        rootStack.translatesAutoresizingMaskIntoConstraints = false
        rootStack.setHuggingPriority(.defaultLow, for: .vertical)
        for view in [sidebar, divider, rootStack] {
            contentView.addSubview(view)
        }

        NSLayoutConstraint.activate([
            sidebar.topAnchor.constraint(equalTo: contentView.topAnchor),
            sidebar.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            sidebar.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            sidebar.widthAnchor.constraint(equalToConstant: Layout.sidebarWidth),

            divider.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor),
            divider.topAnchor.constraint(equalTo: sidebar.topAnchor),
            divider.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor),
            divider.widthAnchor.constraint(equalToConstant: 1),

            rootStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 23),
            rootStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -15),
            rootStack.leadingAnchor.constraint(equalTo: divider.trailingAnchor, constant: Layout.contentInset),
            rootStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -Layout.contentInset)
        ])
        rebuildPage()
    }

    private func makeSidebar() -> NSView {
        let sidebar = NSVisualEffectView()
        sidebar.material = .sidebar
        sidebar.blendingMode = .behindWindow
        sidebar.state = .followsWindowActiveState
        sidebar.translatesAutoresizingMaskIntoConstraints = false

        let name = SettingsViewFactory.label("AutoInput", size: 16, weight: .semibold)
        sidebarIcon.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: nil)
        sidebarIcon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 18, weight: .medium)
        sidebarIcon.translatesAutoresizingMaskIntoConstraints = false

        let brand = NSStackView(views: [sidebarIcon, name])
        brand.orientation = .horizontal
        brand.alignment = .centerY
        brand.spacing = 8
        brand.translatesAutoresizingMaskIntoConstraints = false

        rulesNavigation.target = self
        rulesNavigation.action = #selector(showRulesPage)
        settingsNavigation.target = self
        settingsNavigation.action = #selector(showSettingsPage)

        let navigation = NSStackView(views: [rulesNavigation, settingsNavigation])
        navigation.orientation = .vertical
        navigation.alignment = .leading
        navigation.spacing = 4
        navigation.translatesAutoresizingMaskIntoConstraints = false

        for view in [brand, navigation, enabledBadge] {
            sidebar.addSubview(view)
        }
        NSLayoutConstraint.activate([
            sidebarIcon.widthAnchor.constraint(equalToConstant: 26),
            sidebarIcon.heightAnchor.constraint(equalToConstant: 25),
            brand.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 16),
            brand.topAnchor.constraint(equalTo: sidebar.topAnchor, constant: 24),
            navigation.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 10),
            navigation.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: -10),
            navigation.topAnchor.constraint(equalTo: brand.bottomAnchor, constant: 23),
            rulesNavigation.widthAnchor.constraint(equalTo: navigation.widthAnchor),
            settingsNavigation.widthAnchor.constraint(equalTo: navigation.widthAnchor),
            enabledBadge.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 16),
            enabledBadge.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor, constant: -17)
        ])
        return sidebar
    }

    private func updateNavigation(accentColor: NSColor) {
        sidebarIcon.contentTintColor = accentColor
        rulesNavigation.updateSelection(page == .rules, accentColor: accentColor)
        settingsNavigation.updateSelection(page == .settings, accentColor: accentColor)
    }

    private func rebuildPage() {
        settingsRows.removeAll()
        checkForUpdatesButton = nil
        for view in rootStack.arrangedSubviews {
            rootStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        switch page {
        case .rules:
            addRootArrangedSubview(makePageHeader(
                title: "应用规则",
                subtitle: "为每个应用指定输入法和标点偏好。"
            ))
            addRootArrangedSubview(makeRulesToolbar())
            addRootArrangedSubview(makeRulesCard())
        case .settings:
            addRootArrangedSubview(makePageHeader(
                title: "设置",
                subtitle: "管理自动切换、外观和应用更新。"
            ))
            addRootArrangedSubview(makeSettingsPage())
        }
        let footer = makeStatusBar()
        addRootArrangedSubview(footer)
        statusBar = footer
    }

    private func addRootArrangedSubview(_ view: NSView) {
        rootStack.addArrangedSubview(view)
        view.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true
    }

    private func makePageHeader(title: String, subtitle: String) -> NSView {
        let heading = SettingsViewFactory.label(title, size: 27, weight: .semibold)
        let detail = SettingsViewFactory.label(subtitle, size: 13, color: Style.secondaryText)
        let stack = NSStackView(views: [heading, detail])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.setHuggingPriority(.required, for: .vertical)
        return stack
    }

    private func makeSettingsPage() -> NSView {
        let scrollView = makeScrollView()
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 15
        stack.edgeInsets = NSEdgeInsets(top: 1, left: 1, bottom: 1, right: 1)
        attach(stack, to: scrollView)

        for group in [makeGeneralGroup(), makeChromeWebsiteGroup(), makeInputGroup(), makeAppearanceGroup(), makeUpdateGroup()] {
            stack.addArrangedSubview(group)
            group.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -2).isActive = true
        }

        return scrollView
    }

    private func makeScrollView() -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        return scrollView
    }

    private func attach(_ stack: NSStackView, to scrollView: NSScrollView) {
        let document = FlippedDocumentView()
        document.translatesAutoresizingMaskIntoConstraints = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(stack)
        scrollView.documentView = document

        NSLayoutConstraint.activate([
            document.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            stack.topAnchor.constraint(equalTo: document.topAnchor),
            stack.bottomAnchor.constraint(equalTo: document.bottomAnchor)
        ])
    }

    private func makeAppearanceGroup() -> NSView {
        configureAppearancePopup()
        configureAccentPopup()
        configureDensityPopup()
        configureStatusIconPopup()

        return makeSettingsGroup(
            title: "外观",
            rows: [
                makeSettingRow(
                    symbolName: "circle.lefthalf.filled",
                    title: "显示模式",
                    subtitle: "跟随系统、浅色或深色",
                    control: appearancePopup
                ),
                makeSettingRow(
                    symbolName: "paintpalette",
                    title: "强调色",
                    subtitle: "用于按钮、选中状态和设置图标",
                    control: accentPopup
                ),
                makeSettingRow(
                    symbolName: "rectangle.compress.vertical",
                    title: "界面密度",
                    subtitle: "舒适或紧凑的规则行间距",
                    control: densityPopup
                ),
                makeSettingRow(
                    symbolName: "menubar.rectangle",
                    title: "状态栏图标",
                    subtitle: "键盘、闪光或文字样式",
                    control: statusIconPopup
                )
            ]
        )
    }

    private func makeGeneralGroup() -> NSView {
        enabledSwitch.target = self
        enabledSwitch.action = #selector(enabledChanged)

        launchAtLoginSwitch.target = self
        launchAtLoginSwitch.action = #selector(launchAtLoginChanged)

        return makeSettingsGroup(
            title: "通用",
            rows: [
                makeSettingRow(
                    symbolName: "power",
                    title: "启用 AutoInput",
                    subtitle: "暂停后不再自动切换输入法",
                    control: enabledSwitch
                ),
                makeSettingRow(
                    symbolName: "arrow.up.forward.app",
                    title: "开机自启动",
                    subtitle: "同步 macOS 登录项",
                    control: launchAtLoginSwitch
                )
            ]
        )
    }

    private func makeChromeWebsiteGroup() -> NSView {
        chromeWebsiteSwitch.target = self
        chromeWebsiteSwitch.action = #selector(chromeWebsiteSwitchChanged)
        chromeWebsiteSwitch.setAccessibilityLabel("启用 Chrome 网站规则")

        let setup = NSButton(title: "连接扩展…", target: self, action: #selector(setupChromeExtension))
        let edit = NSButton(title: "管理规则…", target: self, action: #selector(manageChromeWebsiteRules))
        let ruleControls = NSStackView(views: [chromeRuleCount, edit])
        ruleControls.spacing = 8

        return makeSettingsGroup(title: "Chrome 网站规则", rows: [
            makeSettingRow(symbolName: "globe", title: "按域名切换",
                           subtitle: "仅在 Google Chrome 前台使用", control: chromeWebsiteSwitch),
            makeSettingRow(symbolName: "puzzlepiece.extension", title: "本地扩展",
                           subtitle: "仅向 AutoInput 发送域名", control: setup),
            makeSettingRow(symbolName: "list.bullet", title: "域名规则",
                           subtitle: "精确匹配，优先于 Chrome 应用规则", control: ruleControls)
        ])
    }

    @objc private func chromeWebsiteSwitchChanged() {
        config.chromeWebsiteRulesEnabled = chromeWebsiteSwitch.isOn
        onChange(config)
    }

    @objc private func setupChromeExtension() {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = "连接本机 Chrome 扩展"
        alert.informativeText = "扩展需要读取当前标签页的网址来提取域名，并通过 Chrome 的本机消息权限发送给 AutoInput。它不会发送路径、查询参数、网页内容或浏览历史。\n\n继续后，在 Chrome 打开 chrome://extensions，启用开发者模式，选择「加载已解压的扩展程序」，并选取 Finder 中显示的 Chrome 文件夹。"
        alert.addButton(withTitle: "准备连接并显示文件夹")
        alert.addButton(withTitle: "取消")
        alert.beginSheetModal(for: window) { response in
            guard response == .alertFirstButtonReturn else { return }
            do {
                let folder = try ChromeWebsiteBridge.installHost()
                NSWorkspace.shared.activateFileViewerSelecting([folder])
            } catch {
                self.presentChromeWebsiteError("请从已安装的 AutoInput.app 设置连接。\n\(error.localizedDescription)")
            }
        }
    }

    @objc private func manageChromeWebsiteRules() {
        guard let window else { return }
        guard !config.chromeWebsiteRules.isEmpty else {
            editChromeWebsiteRule(at: nil)
            return
        }
        let selector = NSPopUpButton()
        selector.addItems(withTitles: config.chromeWebsiteRules.map { "\($0.domain) · \($0.inputSourceName)" })
        selector.frame.size.width = 310
        selector.setAccessibilityLabel("网站规则")
        let alert = NSAlert()
        alert.messageText = "Chrome 域名规则"
        alert.informativeText = "域名独立匹配，例如 github.com 和 www.github.com 可设置不同的输入法。"
        alert.accessoryView = selector
        alert.addButton(withTitle: "编辑")
        alert.addButton(withTitle: "取消")
        alert.addButton(withTitle: "添加")
        alert.addButton(withTitle: "删除").hasDestructiveAction = true
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self else { return }
            switch response {
            case .alertFirstButtonReturn:
                self.editChromeWebsiteRule(at: selector.indexOfSelectedItem)
            case .alertThirdButtonReturn:
                self.editChromeWebsiteRule(at: nil)
            case .init(rawValue: NSApplication.ModalResponse.alertThirdButtonReturn.rawValue + 1):
                guard self.config.chromeWebsiteRules.indices.contains(selector.indexOfSelectedItem) else { return }
                self.config.chromeWebsiteRules.remove(at: selector.indexOfSelectedItem)
                self.onChange(self.config)
            default:
                break
            }
        }
    }

    private func editChromeWebsiteRule(at index: Int?) {
        guard let window else { return }
        guard !inputSources.isEmpty else {
            presentChromeWebsiteError("请先在 macOS 设置中添加输入法，再刷新输入法列表。")
            return
        }
        let existing = index.flatMap { config.chromeWebsiteRules.indices.contains($0) ? config.chromeWebsiteRules[$0] : nil }
        let field = NSTextField(string: existing?.domain ?? "")
        field.placeholderString = "github.com"
        field.setAccessibilityLabel("域名")
        let picker = NSPopUpButton()
        picker.setAccessibilityLabel("输入法")
        let available = inputSources
        for source in available { picker.addItem(withTitle: source.name) }
        if let existing {
            if let sourceIndex = available.firstIndex(where: { $0.id == existing.inputSourceID }) {
                picker.selectItem(at: sourceIndex)
            } else {
                picker.addItem(withTitle: "\(existing.inputSourceName)（不可用）")
                picker.selectItem(at: available.count)
            }
        }
        let stack = NSStackView(views: [field, picker])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        field.widthAnchor.constraint(equalToConstant: 310).isActive = true
        picker.widthAnchor.constraint(equalToConstant: 310).isActive = true
        stack.frame.size = stack.fittingSize
        let alert = NSAlert()
        alert.messageText = existing == nil ? "添加域名规则" : "编辑域名规则"
        alert.informativeText = "输入域名和目标输入法。国际化域名使用其 ASCII 形式。"
        alert.accessoryView = stack
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn, let self else { return }
            let picked = available.indices.contains(picker.indexOfSelectedItem) ? available[picker.indexOfSelectedItem] : nil
            guard let sourceID = picked?.id ?? existing?.inputSourceID,
                  let sourceName = picked?.name ?? existing?.inputSourceName,
                  let rule = WebsiteInputRule(domain: field.stringValue, inputSourceID: sourceID, inputSourceName: sourceName) else {
                self.presentChromeWebsiteError("请输入有效域名，例如 github.com。不要包含网址协议、端口或路径。")
                return
            }
            guard !self.config.chromeWebsiteRules.enumerated().contains(where: {
                $0.offset != index && $0.element.domain == rule.domain
            }) else {
                self.presentChromeWebsiteError("这个域名已有规则。请在列表中选择该规则进行编辑。")
                return
            }
            if let index, self.config.chromeWebsiteRules.indices.contains(index) {
                self.config.chromeWebsiteRules[index] = rule
            } else {
                self.config.chromeWebsiteRules.append(rule)
            }
            self.onChange(self.config)
        }
    }

    private func presentChromeWebsiteError(_ text: String) {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = "无法完成网站规则操作"
        alert.informativeText = text
        alert.addButton(withTitle: "好")
        alert.beginSheetModal(for: window)
    }

    private func makeInputGroup() -> NSView {
        defaultPopup.target = self
        defaultPopup.action = #selector(defaultSourceChanged)
        defaultPopup.controlSize = .large
        defaultPopup.translatesAutoresizingMaskIntoConstraints = false

        let refreshButton = SettingsViewFactory.actionButton(
            title: "刷新",
            symbolName: "arrow.clockwise",
            target: self,
            action: #selector(refreshInputSourcesClicked),
            accentColor: Style.accentColor(for: config.accentColor)
        )

        let importButton = NSButton(title: "导入…", target: self, action: #selector(importRules))
        let exportButton = NSButton(title: "导出…", target: self, action: #selector(exportRules))
        importButton.setAccessibilityLabel("导入应用规则")
        exportButton.setAccessibilityLabel("导出应用规则")
        let transfer = NSStackView(views: [importButton, exportButton])
        transfer.spacing = 8

        return makeSettingsGroup(
            title: "输入法",
            rows: [
                makeSettingRow(
                    symbolName: "keyboard",
                    title: "默认输入法",
                    subtitle: "未匹配应用时使用",
                    control: defaultPopup
                ),
                makeSettingRow(
                    symbolName: "arrow.clockwise.circle",
                    title: "刷新输入法列表",
                    subtitle: "系统输入法变化后手动同步",
                    control: refreshButton
                ),
                makeSettingRow(
                    symbolName: "arrow.left.arrow.right",
                    title: "迁移应用规则",
                    subtitle: "导入前预览变更，可保留本机规则",
                    control: transfer
                )
            ]
        )
    }

    @objc private func exportRules() {
        guard let window else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "AutoInput-规则.json"
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            do {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                let data = try encoder.encode(ApplicationRuleArchive(config: self.getConfig()))
                guard data.count <= ApplicationRuleArchive.maximumBytes else {
                    throw ApplicationRuleArchive.ArchiveError.fileTooLarge
                }
                try data.write(to: url, options: .atomic)
            } catch {
                self.showTransferMessage("未能导出规则", detail: error.localizedDescription)
            }
        }
    }

    @objc private func importRules() {
        guard let window else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.canChooseDirectories = false
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            do {
                let file = try FileHandle(forReadingFrom: url)
                defer { try? file.close() }
                let data = try file.read(upToCount: ApplicationRuleArchive.maximumBytes + 1) ?? Data()
                self.previewRuleImport(try ApplicationRuleArchive.read(data))
            } catch {
                self.showTransferMessage("无法读取规则文件", detail: error.localizedDescription)
            }
        }
    }

    func previewRuleImport(_ archive: ApplicationRuleArchive) {
        guard let window else { return }
        let plan = ApplicationRuleImportPlan(archive: archive, local: getConfig(), sources: inputSources)
        guard !plan.entries.isEmpty else {
            showTransferMessage("没有规则需要导入", detail: "文件里的规则已在本机，或文件没有应用规则和默认输入法。")
            return
        }

        let preview = ApplicationRuleImportView(plan: plan, sources: inputSources)
        let alert = NSAlert()
        alert.messageText = "预览应用规则导入"
        let conflicts = plan.entries.filter(\.hasConflict).count
        let missing = plan.entries.filter(\.missingSource).count
        alert.informativeText = "\(plan.entries.count - conflicts) 项新增，\(conflicts) 项冲突，\(missing) 项缺少输入法。冲突默认保留本机，缺少输入法的项目可重新指定或跳过。"
        alert.accessoryView = preview.view
        alert.addButton(withTitle: "导入选定规则")
        alert.addButton(withTitle: "取消")
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            let local = self.getConfig()
            guard let merged = plan.merge(into: local, sources: self.inputSources, choices: preview.choices) else {
                self.showTransferMessage("本机规则或输入法已变化", detail: "请重新打开文件查看最新预览。")
                return
            }
            guard merged != local else {
                self.showTransferMessage("没有规则需要导入", detail: "本次选择没有修改任何规则。")
                return
            }
            do {
                try self.onImportRules(merged)
            } catch {
                self.showTransferMessage("无法保存导入的规则", detail: error.localizedDescription)
            }
        }
    }

    private func showTransferMessage(_ title: String, detail: String) {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.addButton(withTitle: "好")
        alert.beginSheetModal(for: window)
    }

    private func makeUpdateGroup() -> NSView {
        currentVersionLabel.font = .systemFont(ofSize: 13, weight: .medium)
        currentVersionLabel.textColor = Style.text
        currentVersionLabel.alignment = .right
        currentVersionLabel.lineBreakMode = .byTruncatingTail
        currentVersionLabel.translatesAutoresizingMaskIntoConstraints = false
        currentVersionLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 120).isActive = true

        automaticUpdateCheckSwitch.target = self
        automaticUpdateCheckSwitch.action = #selector(automaticUpdateCheckChanged)

        automaticUpdateDownloadSwitch.target = self
        automaticUpdateDownloadSwitch.action = #selector(automaticUpdateDownloadChanged)

        let checkButton = SettingsViewFactory.actionButton(
            title: "检查更新",
            symbolName: "arrow.down.circle",
            target: self,
            action: #selector(checkForUpdatesClicked),
            accentColor: Style.accentColor(for: config.accentColor)
        )
        checkButton.toolTip = "通过 Sparkle 检查 GitHub Release"
        checkForUpdatesButton = checkButton

        return makeSettingsGroup(
            title: "更新",
            rows: [
                makeSettingRow(
                    symbolName: "number",
                    title: "当前版本",
                    subtitle: getUpdateSettings().statusText,
                    control: currentVersionLabel
                ),
                makeSettingRow(
                    symbolName: "arrow.triangle.2.circlepath",
                    title: "自动检查更新",
                    subtitle: "按 Sparkle 默认频率检查新版本",
                    control: automaticUpdateCheckSwitch
                ),
                makeSettingRow(
                    symbolName: "square.and.arrow.down",
                    title: "自动下载更新",
                    subtitle: "安装或重启前仍由你确认",
                    control: automaticUpdateDownloadSwitch
                ),
                makeSettingRow(
                    symbolName: "arrow.down.circle",
                    title: "手动检查",
                    subtitle: "立即检查 GitHub Release",
                    control: checkButton
                )
            ]
        )
    }

    private func makeSettingsGroup(title: String, rows: [NSView]) -> NSView {
        SettingsGroupView(title: title, rows: rows)
    }

    private func makeSettingRow(symbolName: String, title: String, subtitle: String, control: NSView) -> NSView {
        let row = SettingsRowView(
            symbolName: symbolName,
            title: title,
            subtitle: subtitle,
            control: control,
            accentColor: Style.accentColor(for: config.accentColor)
        )
        settingsRows.append(row)
        return row
    }

    private func makeRulesCard() -> NSView {
        let card = SettingsSurfaceView(.card)
        card.translatesAutoresizingMaskIntoConstraints = false
        let scrollView = makeScrollView()

        rowsStack.orientation = .vertical
        rowsStack.alignment = .leading
        rowsStack.spacing = 2
        rowsStack.edgeInsets = NSEdgeInsets(top: 4, left: RuleRowView.Layout.listInset, bottom: 4, right: RuleRowView.Layout.listInset)
        attach(rowsStack, to: scrollView)

        let headers = makeRuleColumnHeaders()
        let separator = SettingsViewFactory.separator()
        let stack = NSStackView(views: [headers, separator, scrollView])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 1),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -1),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 1),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -1),
            headers.trailingAnchor.constraint(equalTo: scrollView.contentView.trailingAnchor),
            separator.widthAnchor.constraint(equalTo: stack.widthAnchor),
            scrollView.widthAnchor.constraint(equalTo: stack.widthAnchor),
            scrollView.heightAnchor.constraint(greaterThanOrEqualToConstant: 110)
        ])
        return card
    }

    private func makeRuleColumnHeaders() -> NSView {
        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false
        let app = SettingsViewFactory.label("应用", size: 11, weight: .semibold, color: Style.secondaryText)
        let input = SettingsViewFactory.label("输入法", size: 11, weight: .semibold, color: Style.secondaryText)
        let punctuation = SettingsViewFactory.label("英文标点", size: 11, weight: .semibold, color: Style.secondaryText)
        for label in [app, input, punctuation] {
            label.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(label)
            label.centerYAnchor.constraint(equalTo: container.centerYAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            container.heightAnchor.constraint(equalToConstant: 30),
            app.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: RuleRowView.Layout.listInset + RuleRowView.Layout.iconInset),
            punctuation.centerXAnchor.constraint(equalTo: container.trailingAnchor, constant: -RuleRowView.Layout.listInset - RuleRowView.Layout.punctuationInset),
            input.leadingAnchor.constraint(equalTo: punctuation.centerXAnchor, constant: -RuleRowView.Layout.inputOffset + 5)
        ])
        return container
    }

    private func makeRulesToolbar() -> NSView {
        searchField.placeholderString = "搜索应用"
        searchField.setAccessibilityLabel("搜索应用规则")
        searchField.delegate = self
        searchField.controlSize = .large
        searchField.translatesAutoresizingMaskIntoConstraints = false

        let spacer = NSView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let accent = Style.accentColor(for: config.accentColor)
        let addButton = SettingsViewFactory.actionButton(
            title: "添加应用",
            symbolName: "plus",
            target: self,
            action: #selector(showAddApplicationMenu(_:)),
            accentColor: accent
        )
        addButton.attributedTitle = NSAttributedString(
            string: addButton.title,
            attributes: [.foregroundColor: accent, .font: NSFont.systemFont(ofSize: 13, weight: .semibold)]
        )
        addButton.toolTip = "从正在运行的应用或应用文件添加"
        addButton.setContentCompressionResistancePriority(.required, for: .horizontal)

        removeButton.target = self
        removeButton.action = #selector(removeSelectedRule)
        SettingsViewFactory.configureIconButton(
            removeButton,
            symbolName: "trash",
            accessibilityDescription: "移除所选规则",
            toolTip: "移除所选规则",
            accentColor: .secondaryLabelColor
        )

        let toolbar = NSStackView(views: [searchField, spacer, removeButton, addButton])
        toolbar.orientation = .horizontal
        toolbar.alignment = .centerY
        toolbar.spacing = 8
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        searchField.widthAnchor.constraint(equalToConstant: 215).isActive = true
        return toolbar
    }

    private func makeStatusBar() -> NSView {
        countLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        countLabel.textColor = Style.secondaryText
        countLabel.isHidden = page == .settings
        countLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.alignment = .right

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let bar = NSStackView(views: [countLabel, spacer, statusLabel])
        bar.orientation = .horizontal
        bar.alignment = .firstBaseline
        bar.spacing = 10
        bar.translatesAutoresizingMaskIntoConstraints = false
        return bar
    }

    private func rebuildRows() {
        rowsStack.arrangedSubviews.forEach { view in
            rowsStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        let rules = visibleRules
        if rules.isEmpty {
            let empty = EmptyRulesView(isSearching: !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            addRuleListItem(empty)
            empty.heightAnchor.constraint(equalToConstant: 104).isActive = true
            return
        }

        for rule in rules {
            let row = RuleRowView(
                rule: rule,
                inputSources: inputSources,
                isSelected: selectedBundleID == rule.bundleID,
                density: config.interfaceDensity,
                accentColor: config.accentColor,
                onSelect: { [weak self] in
                    self?.selectedBundleID = rule.bundleID
                    self?.updateRuleSelection()
                },
                onInputSourceChange: { [weak self] selection in
                    self?.updateRule(rule.bundleID, selection: selection)
                },
                onPunctuationChange: { [weak self] enabled in
                    self?.updateRule(rule.bundleID, forceEnglishPunctuation: enabled)
                }
            )
            addRuleListItem(row)
        }

        if shouldRevealSelection {
            shouldRevealSelection = false
            window?.contentView?.layoutSubtreeIfNeeded()
            if let row = rowsStack.arrangedSubviews
                .compactMap({ $0 as? RuleRowView })
                .first(where: { $0.bundleID == selectedBundleID }) {
                row.scrollToVisible(row.bounds)
            }
        }
    }

    private func addRuleListItem(_ view: NSView) {
        rowsStack.addArrangedSubview(view)
        view.widthAnchor.constraint(
            equalTo: rowsStack.widthAnchor,
            constant: -2 * RuleRowView.Layout.listInset
        ).isActive = true
    }

    private func updateRuleSelection() {
        removeButton.isEnabled = selectedBundleID != nil
        for case let row as RuleRowView in rowsStack.arrangedSubviews {
            row.setSelected(row.bundleID == selectedBundleID)
        }
    }

    private func reloadDefaultPopup() {
        defaultPopup.reloadInputSources(inputSources, selectedID: config.defaultInputSourceID)
    }

    private func configureAppearancePopup() {
        appearancePopup.configureForSettings(target: self, action: #selector(appearanceChanged), toolTip: "显示模式")
    }

    private func reloadAppearancePopup() {
        appearancePopup.reload(options: SettingsPopupOptions.appearance, selected: config.appearanceMode)
    }

    private func configureAccentPopup() {
        accentPopup.configureForSettings(target: self, action: #selector(accentChanged), toolTip: "强调色")
    }

    private func reloadAccentPopup() {
        accentPopup.reload(options: SettingsPopupOptions.accent, selected: config.accentColor)
    }

    private func configureDensityPopup() {
        densityPopup.configureForSettings(target: self, action: #selector(densityChanged), toolTip: "界面密度")
    }

    private func reloadDensityPopup() {
        densityPopup.reload(options: SettingsPopupOptions.density, selected: config.interfaceDensity)
    }

    private func configureStatusIconPopup() {
        statusIconPopup.configureForSettings(target: self, action: #selector(statusIconChanged), toolTip: "状态栏图标")
    }

    private func reloadStatusIconPopup() {
        statusIconPopup.reload(options: SettingsPopupOptions.statusIcon, selected: config.statusBarIcon)
    }

    private func reloadUpdateControls() {
        let state = getUpdateSettings()
        currentVersionLabel.stringValue = state.currentVersion
        automaticUpdateCheckSwitch.isOn = state.automaticallyChecksForUpdates
        automaticUpdateCheckSwitch.isEnabled = state.isConfigured
        automaticUpdateDownloadSwitch.isOn = state.automaticallyDownloadsUpdates
        automaticUpdateDownloadSwitch.isEnabled = state.isConfigured
        checkForUpdatesButton?.isEnabled = state.canCheckForUpdates
    }

    private func updateRule(_ bundleID: String, selection: AppInputRuleSelection) {
        guard config.updateRule(bundleID: bundleID, selection: selection) else { return }
        onChange(config)
        reload(config: config)
    }

    private func updateRule(_ bundleID: String, forceEnglishPunctuation: Bool) {
        guard config.updateRule(bundleID: bundleID, forceEnglishPunctuation: forceEnglishPunctuation) else { return }
        onChange(config)
    }

    private func updateCount() {
        let total = config.rules.count
        let visible = visibleRules.count
        if searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            countLabel.stringValue = "\(total) 条规则"
        } else {
            countLabel.stringValue = "显示 \(visible) / \(total) 条规则"
        }
    }

    @objc private func enabledChanged() {
        config.isEnabled = enabledSwitch.isOn
        onChange(config)
        reload(config: config)
    }

    @objc private func launchAtLoginChanged() {
        config.launchAtLogin = launchAtLoginSwitch.isOn
        onChange(config)
    }

    @objc private func automaticUpdateCheckChanged() {
        onAutomaticUpdateCheckChange(automaticUpdateCheckSwitch.isOn)
        reloadUpdateControls()
    }

    @objc private func automaticUpdateDownloadChanged() {
        onAutomaticUpdateDownloadChange(automaticUpdateDownloadSwitch.isOn)
        reloadUpdateControls()
    }

    @objc private func checkForUpdatesClicked() {
        onCheckForUpdates()
        reloadUpdateControls()
    }

    @objc private func appearanceChanged() {
        guard let mode = appearancePopup.selectedValue(AppAppearanceMode.self) else {
            return
        }
        config.appearanceMode = mode
        applyAppearance()
        onChange(config)
    }

    @objc private func accentChanged() {
        guard let color = accentPopup.selectedValue(AppAccentColor.self) else {
            return
        }
        config.accentColor = color
        onChange(config)
    }

    @objc private func densityChanged() {
        guard let density = densityPopup.selectedValue(AppInterfaceDensity.self) else {
            return
        }
        config.interfaceDensity = density
        onChange(config)
        reload(config: config)
    }

    @objc private func statusIconChanged() {
        guard let icon = statusIconPopup.selectedValue(AppStatusBarIcon.self) else {
            return
        }
        config.statusBarIcon = icon
        onChange(config)
        reload(config: config)
    }

    @objc private func showSettingsPage() {
        show(page: .settings)
    }

    @objc private func showRulesPage() {
        show(page: .rules)
    }

    @objc private func refreshInputSourcesClicked() {
        onRefreshInputSources()
    }

    @objc private func showAddApplicationMenu(_ sender: NSButton) {
        addApplicationPopover?.close()

        let picker = RunningApplicationsPickerView(
            applications: runningApplications(),
            onSelect: { [weak self] application in
                self?.addApplicationPopover?.close()
                self?.onAddRunningApplication(application)
            },
            onChooseFile: { [weak self] in
                self?.addApplicationPopover?.close()
                self?.chooseApplication()
            }
        )

        let controller = NSViewController()
        controller.view = picker

        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentViewController = controller
        popover.contentSize = picker.frame.size
        popover.appearance = window?.appearance
        addApplicationPopover = popover
        popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .maxY)
    }

    @objc private func chooseApplication() {
        let panel = NSOpenPanel()
        panel.title = "选择应用"
        panel.prompt = "添加规则"
        panel.message = "选择一个 .app 应用，即使它现在没有运行也可以添加。"
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if #available(macOS 12.0, *) {
            panel.allowedContentTypes = [.applicationBundle]
        } else {
            panel.allowedFileTypes = ["app"]
        }

        guard let window else {
            if panel.runModal() == .OK, let url = panel.url {
                onAddApplication(url)
            }
            return
        }

        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            self?.onAddApplication(url)
        }
    }

    @objc private func removeSelectedRule() {
        guard let selectedBundleID,
              let rule = config.rules.first(where: { $0.bundleID == selectedBundleID }) else { return }

        let alert = NSAlert()
        alert.messageText = "移除“\(rule.appName)”的输入法规则？"
        alert.informativeText = "移除后，这个应用会使用默认输入法。"
        alert.addButton(withTitle: "移除")
        alert.addButton(withTitle: "取消")
        alert.alertStyle = .warning

        let response = alert.runModal()
        guard response == .alertFirstButtonReturn else { return }

        config.removeRule(bundleID: selectedBundleID)
        self.selectedBundleID = visibleRules.first?.bundleID
        onChange(config)
        reload(config: config)
    }

    @objc private func defaultSourceChanged() {
        let source = defaultPopup.selectedRepresentedString.flatMap { sourceID in
            inputSources.first { $0.id == sourceID }
        }
        config.setDefaultInputSource(source)
        onChange(config)
    }

    private func updateStatus() {
        statusLabel.stringValue = statusMessage
        statusLabel.textColor = Style.secondaryText
        statusLabel.toolTip = statusMessage.isEmpty ? nil : statusMessage
        statusBar?.isHidden = page == .settings && statusMessage.isEmpty
    }

    private func applyAppearance() {
        let appearance = SettingsStyle.appearance(for: config.appearanceMode)
        if window?.appearance?.name != appearance?.name {
            window?.appearance = appearance
        }
        addApplicationPopover?.appearance = appearance
    }
}
