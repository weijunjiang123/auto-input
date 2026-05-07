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
    private let runningApplications: () -> [RunningApplicationCandidate]
    private let onAddRunningApplication: (RunningApplicationCandidate) -> Void
    private let onAddApplication: (URL) -> Void
    private let onRefreshInputSources: () -> Void
    private let getUpdateSettings: () -> UpdateSettingsState
    private let onAutomaticUpdateCheckChange: (Bool) -> Void
    private let onAutomaticUpdateDownloadChange: (Bool) -> Void
    private let onCheckForUpdates: () -> Void

    private enum Layout {
        static let windowWidth: CGFloat = 760
        static let windowHeight: CGFloat = 610
        static let windowMinWidth: CGFloat = 640
        static let windowMinHeight: CGFloat = 430
        static let contentInset: CGFloat = 32
    }

    private let rootStack = NSStackView()
    private let defaultPopup = NSPopUpButton()
    private let enabledSwitch = AccentSwitchControl()
    private let enabledBadge = BadgeView()
    private let rowsStack = NSStackView()
    private let searchField = NSSearchField()
    private let appearancePopup = NSPopUpButton()
    private let accentPopup = NSPopUpButton()
    private let densityPopup = NSPopUpButton()
    private let statusIconPopup = NSPopUpButton()
    private let launchAtLoginSwitch = AccentSwitchControl()
    private let automaticUpdateCheckSwitch = AccentSwitchControl()
    private let automaticUpdateDownloadSwitch = AccentSwitchControl()
    private let currentVersionLabel = NSTextField(labelWithString: "")
    private let countLabel = NSTextField(labelWithString: "")
    private let statusLabel = NSTextField(labelWithString: "")
    private var removeButton: NSButton!
    private var checkForUpdatesButton: NSButton?
    private var addApplicationPopover: NSPopover?
    private var styledCards: [NSView] = []

    private var selectedBundleID: String?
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
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(systemAppearanceChanged),
            name: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
        buildUI()
        reload(config: config)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        DistributedNotificationCenter.default().removeObserver(self)
    }

    func windowWillClose(_ notification: Notification) {
        onClose?()
    }

    func show(page: Page) {
        guard self.page != page else {
            reload(config: getConfig())
            return
        }

        self.page = page
        rebuildUIForAppearanceChange()
        reload(config: getConfig())
    }

    func reload(config: AutoInputConfig) {
        self.config = config

        if let selectedBundleID,
           !config.rules.contains(where: { $0.bundleID == selectedBundleID }) {
            self.selectedBundleID = visibleRules.first?.bundleID
        } else if selectedBundleID == nil {
            selectedBundleID = visibleRules.first?.bundleID
        }

        enabledSwitch.isOn = config.isEnabled
        enabledSwitch.accentColor = Style.accentColor(for: config.accentColor)
        enabledBadge.setEnabled(config.isEnabled)
        launchAtLoginSwitch.isOn = config.launchAtLogin
        launchAtLoginSwitch.accentColor = Style.accentColor(for: config.accentColor)
        automaticUpdateCheckSwitch.accentColor = Style.accentColor(for: config.accentColor)
        automaticUpdateDownloadSwitch.accentColor = Style.accentColor(for: config.accentColor)
        removeButton?.isEnabled = selectedBundleID != nil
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
        applyTheme()
    }

    func selectRule(bundleID: String) {
        selectedBundleID = bundleID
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
        guard let contentView = window?.contentView else { return }
        contentView.wantsLayer = true
        contentView.layer?.backgroundColor = Style.background.cgColor

        rootStack.orientation = .vertical
        rootStack.alignment = .width
        rootStack.spacing = 10
        rootStack.edgeInsets = NSEdgeInsets(top: 18, left: 0, bottom: 14, right: 0)
        rootStack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(rootStack)

        NSLayoutConstraint.activate([
            rootStack.topAnchor.constraint(equalTo: contentView.topAnchor),
            rootStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            rootStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: Layout.contentInset),
            rootStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -Layout.contentInset)
        ])

        switch page {
        case .rules:
            addRootArrangedSubview(makeRulesHeader())
            addRootArrangedSubview(makeRulesCard())
        case .settings:
            addRootArrangedSubview(makeSettingsHeader())
            addRootArrangedSubview(makeSettingsPage())
        }
        addRootArrangedSubview(makeStatusBar())
    }

    private func addRootArrangedSubview(_ view: NSView) {
        rootStack.addArrangedSubview(view)
        view.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true
    }

    private func rebuildUIForAppearanceChange() {
        styledCards.removeAll()
        rowsStack.arrangedSubviews.forEach { view in
            rowsStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        rootStack.arrangedSubviews.forEach { view in
            rootStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        rootStack.removeFromSuperview()
        buildUI()
    }

    private func makeRulesHeader() -> NSView {
        let header = NSView()
        header.translatesAutoresizingMaskIntoConstraints = false
        header.heightAnchor.constraint(equalToConstant: 54).isActive = true

        let title = NSTextField(labelWithString: "规则管理")
        title.font = .systemFont(ofSize: 21, weight: .semibold)
        title.textColor = Style.text

        let subtitle = NSTextField(labelWithString: "按应用自动切换输入法")
        subtitle.font = .systemFont(ofSize: 12, weight: .regular)
        subtitle.textColor = Style.secondaryText

        let titleStack = NSStackView(views: [title, subtitle])
        titleStack.orientation = .vertical
        titleStack.spacing = 3
        titleStack.alignment = .leading
        titleStack.translatesAutoresizingMaskIntoConstraints = false

        let settingsButton = NSButton(title: "", target: self, action: #selector(showSettingsPage))
        settingsButton.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: "设置")
        settingsButton.imagePosition = .imageOnly
        settingsButton.bezelStyle = .rounded
        settingsButton.controlSize = .large
        settingsButton.contentTintColor = Style.accentColor(for: config.accentColor)
        settingsButton.toolTip = "设置"

        let switchStack = NSStackView(views: [enabledBadge, settingsButton])
        switchStack.orientation = .horizontal
        switchStack.alignment = .centerY
        switchStack.spacing = 8
        switchStack.translatesAutoresizingMaskIntoConstraints = false

        header.addSubview(titleStack)
        header.addSubview(switchStack)

        NSLayoutConstraint.activate([
            titleStack.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            titleStack.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            titleStack.trailingAnchor.constraint(lessThanOrEqualTo: switchStack.leadingAnchor, constant: -18),

            switchStack.trailingAnchor.constraint(equalTo: header.trailingAnchor),
            switchStack.centerYAnchor.constraint(equalTo: header.centerYAnchor)
        ])

        return header
    }

    private func makeSettingsHeader() -> NSView {
        let header = NSView()
        header.translatesAutoresizingMaskIntoConstraints = false
        header.heightAnchor.constraint(equalToConstant: 54).isActive = true

        let backButton = NSButton(title: "返回", target: self, action: #selector(showRulesPage))
        backButton.image = NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "返回")
        backButton.imagePosition = .imageLeft
        backButton.bezelStyle = .rounded
        backButton.controlSize = .large
        backButton.contentTintColor = Style.accentColor(for: config.accentColor)
        backButton.translatesAutoresizingMaskIntoConstraints = false

        let title = NSTextField(labelWithString: "设置")
        title.font = .systemFont(ofSize: 21, weight: .semibold)
        title.textColor = Style.text

        let subtitle = NSTextField(labelWithString: "外观、启动和全局行为")
        subtitle.font = .systemFont(ofSize: 12, weight: .regular)
        subtitle.textColor = Style.secondaryText

        let titleStack = NSStackView(views: [title, subtitle])
        titleStack.orientation = .vertical
        titleStack.spacing = 3
        titleStack.alignment = .leading
        titleStack.translatesAutoresizingMaskIntoConstraints = false

        header.addSubview(backButton)
        header.addSubview(titleStack)

        NSLayoutConstraint.activate([
            backButton.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            backButton.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            backButton.widthAnchor.constraint(equalToConstant: 82),

            titleStack.leadingAnchor.constraint(equalTo: backButton.trailingAnchor, constant: 12),
            titleStack.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            titleStack.trailingAnchor.constraint(lessThanOrEqualTo: header.trailingAnchor)
        ])

        return header
    }

    private func makeSettingsPage() -> NSView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.heightAnchor.constraint(greaterThanOrEqualToConstant: 320).isActive = true

        let document = FlippedDocumentView()
        document.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = document

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .width
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            stack.topAnchor.constraint(equalTo: document.topAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: document.bottomAnchor),
            stack.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor)
        ])

        addSettingsPageGroup(makeAppearanceGroup(), to: stack)
        addSettingsPageGroup(makeGeneralGroup(), to: stack)
        addSettingsPageGroup(makeInputGroup(), to: stack)
        addSettingsPageGroup(makeUpdateGroup(), to: stack)

        return scrollView
    }

    private func addSettingsPageGroup(_ group: NSView, to stack: NSStackView) {
        stack.addArrangedSubview(group)
        group.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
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

    private func makeInputGroup() -> NSView {
        defaultPopup.target = self
        defaultPopup.action = #selector(defaultSourceChanged)
        defaultPopup.controlSize = .large
        defaultPopup.translatesAutoresizingMaskIntoConstraints = false

        let refreshButton = NSButton(title: "刷新", target: self, action: #selector(refreshInputSourcesClicked))
        refreshButton.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: "刷新")
        refreshButton.imagePosition = .imageLeft
        refreshButton.bezelStyle = .rounded
        refreshButton.controlSize = .large
        refreshButton.contentTintColor = Style.accentColor(for: config.accentColor)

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
                )
            ]
        )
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

        let checkButton = NSButton(title: "检查更新", target: self, action: #selector(checkForUpdatesClicked))
        checkButton.image = NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: "检查更新")
        checkButton.imagePosition = .imageLeft
        checkButton.bezelStyle = .rounded
        checkButton.controlSize = .large
        checkButton.contentTintColor = Style.accentColor(for: config.accentColor)
        checkButton.toolTip = "通过 Sparkle 检查 GitHub Release"
        checkButton.translatesAutoresizingMaskIntoConstraints = false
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
        let card = makeCard()

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        titleLabel.textColor = Style.secondaryText
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let titleContainer = NSView()
        titleContainer.translatesAutoresizingMaskIntoConstraints = false
        titleContainer.heightAnchor.constraint(equalToConstant: 34).isActive = true
        titleContainer.addSubview(titleLabel)
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: titleContainer.leadingAnchor, constant: 14),
            titleLabel.centerYAnchor.constraint(equalTo: titleContainer.centerYAnchor, constant: 2)
        ])

        addSettingsGroupRow(titleContainer, to: stack)
        for (index, row) in rows.enumerated() {
            if index > 0 {
                addSettingsGroupRow(makeSeparator(), to: stack)
            }
            addSettingsGroupRow(row, to: stack)
        }

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            stack.topAnchor.constraint(equalTo: card.topAnchor),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor)
        ])

        return card
    }

    private func addSettingsGroupRow(_ row: NSView, to stack: NSStackView) {
        stack.addArrangedSubview(row)
        row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    private func makeSettingRow(symbolName: String, title: String, subtitle: String, control: NSView) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.heightAnchor.constraint(equalToConstant: 58).isActive = true

        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        icon.contentTintColor = Style.accentColor(for: config.accentColor)
        icon.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 13, weight: .medium)
        titleLabel.textColor = Style.text

        let subtitleLabel = NSTextField(labelWithString: subtitle)
        subtitleLabel.font = .systemFont(ofSize: 12, weight: .regular)
        subtitleLabel.textColor = Style.secondaryText
        subtitleLabel.lineBreakMode = .byTruncatingTail

        let textStack = NSStackView(views: [titleLabel, subtitleLabel])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 3
        textStack.translatesAutoresizingMaskIntoConstraints = false

        control.translatesAutoresizingMaskIntoConstraints = false

        row.addSubview(icon)
        row.addSubview(textStack)
        row.addSubview(control)

        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 14),
            icon.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 24),
            icon.heightAnchor.constraint(equalToConstant: 24),

            textStack.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 10),
            textStack.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: control.leadingAnchor, constant: -14),

            control.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -14),
            control.centerYAnchor.constraint(equalTo: row.centerYAnchor)
        ])

        return row
    }

    private func makeRulesCard() -> NSView {
        let card = makeCard()
        card.heightAnchor.constraint(greaterThanOrEqualToConstant: 278).isActive = true

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            stack.topAnchor.constraint(equalTo: card.topAnchor),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor)
        ])

        stack.addArrangedSubview(makeRulesToolbar())
        stack.addArrangedSubview(makeSeparator())
        stack.addArrangedSubview(makeRulesScrollArea())

        return card
    }

    private func makeRulesToolbar() -> NSView {
        let toolbar = NSView()
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        toolbar.heightAnchor.constraint(equalToConstant: 42).isActive = true

        let title = NSTextField(labelWithString: "规则")
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        title.textColor = Style.text

        countLabel.font = .systemFont(ofSize: 12, weight: .medium)
        countLabel.textColor = Style.secondaryText

        let titleStack = NSStackView(views: [title, countLabel])
        titleStack.orientation = .horizontal
        titleStack.alignment = .firstBaseline
        titleStack.spacing = 6
        titleStack.translatesAutoresizingMaskIntoConstraints = false

        searchField.placeholderString = "搜索"
        searchField.delegate = self
        searchField.controlSize = .large
        searchField.translatesAutoresizingMaskIntoConstraints = false

        let addButton = NSButton(title: "", target: self, action: #selector(showAddApplicationMenu(_:)))
        addButton.image = NSImage(systemSymbolName: "plus", accessibilityDescription: "添加应用")
        addButton.imagePosition = .imageOnly
        addButton.bezelStyle = .rounded
        addButton.controlSize = .large
        addButton.contentTintColor = Style.accentColor(for: config.accentColor)
        addButton.toolTip = "从正在运行的应用或应用文件添加输入法规则"

        removeButton = NSButton(title: "", target: self, action: #selector(removeSelectedRule))
        removeButton.image = NSImage(systemSymbolName: "minus", accessibilityDescription: "移除所选")
        removeButton.imagePosition = .imageOnly
        removeButton.bezelStyle = .rounded
        removeButton.controlSize = .large
        removeButton.contentTintColor = Style.accentColor(for: config.accentColor)
        removeButton.toolTip = "移除当前选中的应用规则"

        let toolbarViews: [NSView] = [titleStack, searchField, addButton, removeButton]
        for view in toolbarViews {
            toolbar.addSubview(view)
            view.translatesAutoresizingMaskIntoConstraints = false
        }

        NSLayoutConstraint.activate([
            titleStack.leadingAnchor.constraint(equalTo: toolbar.leadingAnchor, constant: 14),
            titleStack.centerYAnchor.constraint(equalTo: toolbar.centerYAnchor),

            removeButton.trailingAnchor.constraint(equalTo: toolbar.trailingAnchor, constant: -12),
            removeButton.centerYAnchor.constraint(equalTo: toolbar.centerYAnchor),

            addButton.trailingAnchor.constraint(equalTo: removeButton.leadingAnchor, constant: -6),
            addButton.centerYAnchor.constraint(equalTo: toolbar.centerYAnchor),

            searchField.trailingAnchor.constraint(equalTo: addButton.leadingAnchor, constant: -8),
            searchField.centerYAnchor.constraint(equalTo: toolbar.centerYAnchor),
            searchField.widthAnchor.constraint(equalToConstant: 150),
            searchField.leadingAnchor.constraint(greaterThanOrEqualTo: titleStack.trailingAnchor, constant: 12)
        ])

        return toolbar
    }

    private func makeRulesScrollArea() -> NSView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        rowsStack.orientation = .vertical
        rowsStack.alignment = .leading
        rowsStack.spacing = 4
        rowsStack.edgeInsets = NSEdgeInsets(top: 7, left: 7, bottom: 7, right: 7)
        rowsStack.translatesAutoresizingMaskIntoConstraints = false

        let document = FlippedDocumentView()
        document.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(rowsStack)
        scrollView.documentView = document

        NSLayoutConstraint.activate([
            rowsStack.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            rowsStack.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            rowsStack.topAnchor.constraint(equalTo: document.topAnchor),
            rowsStack.bottomAnchor.constraint(lessThanOrEqualTo: document.bottomAnchor),
            rowsStack.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor)
        ])

        return scrollView
    }

    private func makeStatusBar() -> NSView {
        let bar = NSView()
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.heightAnchor.constraint(equalToConstant: 18).isActive = true

        statusLabel.font = .systemFont(ofSize: 12, weight: .medium)
        statusLabel.textColor = Style.secondaryText
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(statusLabel)

        NSLayoutConstraint.activate([
            statusLabel.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            statusLabel.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: bar.trailingAnchor)
        ])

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
            rowsStack.addArrangedSubview(empty)
            empty.widthAnchor.constraint(equalTo: rowsStack.widthAnchor, constant: -14).isActive = true
            empty.heightAnchor.constraint(equalToConstant: 108).isActive = true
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
                    self?.reload(config: self?.config ?? .empty)
                },
                onInputSourceChange: { [weak self] source in
                    self?.updateRule(rule.bundleID, source: source)
                },
                onPunctuationChange: { [weak self] enabled in
                    self?.updateRule(rule.bundleID, forceEnglishPunctuation: enabled)
                }
            )
            rowsStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: rowsStack.widthAnchor, constant: -14).isActive = true
        }
    }

    private func reloadDefaultPopup() {
        defaultPopup.removeAllItems()
        defaultPopup.addItem(withTitle: "不切换")
        defaultPopup.lastItem?.representedObject = ""
        for source in inputSources {
            defaultPopup.addItem(withTitle: source.name)
            defaultPopup.lastItem?.representedObject = source.id
        }

        if let id = config.defaultInputSourceID,
           let index = defaultPopup.itemArray.firstIndex(where: { $0.representedObject as? String == id }) {
            defaultPopup.selectItem(at: index)
        } else {
            defaultPopup.selectItem(at: 0)
        }
    }

    private func configureAppearancePopup() {
        appearancePopup.target = self
        appearancePopup.action = #selector(appearanceChanged)
        appearancePopup.controlSize = .large
        appearancePopup.toolTip = "显示模式"
        appearancePopup.translatesAutoresizingMaskIntoConstraints = false
    }

    private func reloadAppearancePopup() {
        appearancePopup.removeAllItems()

        let items: [(String, AppAppearanceMode)] = [
            ("跟随系统", .system),
            ("浅色", .light),
            ("深色", .dark)
        ]

        for (title, mode) in items {
            appearancePopup.addItem(withTitle: title)
            appearancePopup.lastItem?.representedObject = mode.rawValue
        }

        if let index = appearancePopup.itemArray.firstIndex(where: {
            $0.representedObject as? String == config.appearanceMode.rawValue
        }) {
            appearancePopup.selectItem(at: index)
        }
    }

    private func configureAccentPopup() {
        accentPopup.target = self
        accentPopup.action = #selector(accentChanged)
        accentPopup.controlSize = .large
        accentPopup.toolTip = "强调色"
        accentPopup.translatesAutoresizingMaskIntoConstraints = false
    }

    private func reloadAccentPopup() {
        accentPopup.removeAllItems()

        let items: [(String, AppAccentColor)] = [
            ("跟随系统", .system),
            ("蓝色", .blue),
            ("绿色", .green),
            ("橙色", .orange),
            ("粉色", .pink)
        ]

        for (title, color) in items {
            accentPopup.addItem(withTitle: title)
            accentPopup.lastItem?.representedObject = color.rawValue
        }

        if let index = accentPopup.itemArray.firstIndex(where: {
            $0.representedObject as? String == config.accentColor.rawValue
        }) {
            accentPopup.selectItem(at: index)
        }
    }

    private func configureDensityPopup() {
        densityPopup.target = self
        densityPopup.action = #selector(densityChanged)
        densityPopup.controlSize = .large
        densityPopup.toolTip = "界面密度"
        densityPopup.translatesAutoresizingMaskIntoConstraints = false
    }

    private func reloadDensityPopup() {
        densityPopup.removeAllItems()

        let items: [(String, AppInterfaceDensity)] = [
            ("舒适", .comfortable),
            ("紧凑", .compact)
        ]

        for (title, density) in items {
            densityPopup.addItem(withTitle: title)
            densityPopup.lastItem?.representedObject = density.rawValue
        }

        if let index = densityPopup.itemArray.firstIndex(where: {
            $0.representedObject as? String == config.interfaceDensity.rawValue
        }) {
            densityPopup.selectItem(at: index)
        }
    }

    private func configureStatusIconPopup() {
        statusIconPopup.target = self
        statusIconPopup.action = #selector(statusIconChanged)
        statusIconPopup.controlSize = .large
        statusIconPopup.toolTip = "状态栏图标"
        statusIconPopup.translatesAutoresizingMaskIntoConstraints = false
    }

    private func reloadStatusIconPopup() {
        statusIconPopup.removeAllItems()

        let items: [(String, AppStatusBarIcon)] = [
            ("键盘", .keyboard),
            ("闪光", .sparkles),
            ("文字", .text)
        ]

        for (title, icon) in items {
            statusIconPopup.addItem(withTitle: title)
            statusIconPopup.lastItem?.representedObject = icon.rawValue
        }

        if let index = statusIconPopup.itemArray.firstIndex(where: {
            $0.representedObject as? String == config.statusBarIcon.rawValue
        }) {
            statusIconPopup.selectItem(at: index)
        }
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

    private func updateRule(_ bundleID: String, source: InputSourceDescriptor) {
        guard let index = config.rules.firstIndex(where: { $0.bundleID == bundleID }) else { return }
        config.rules[index].inputSourceID = source.id
        config.rules[index].inputSourceName = source.name
        onChange(config)
        reload(config: config)
    }

    private func updateRule(_ bundleID: String, forceEnglishPunctuation: Bool) {
        guard let index = config.rules.firstIndex(where: { $0.bundleID == bundleID }) else { return }
        config.rules[index].forceEnglishPunctuation = forceEnglishPunctuation
        onChange(config)
    }

    private func updateCount() {
        let total = config.rules.count
        let visible = visibleRules.count
        if searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            countLabel.stringValue = "· \(total) 条"
        } else {
            countLabel.stringValue = "· \(visible) / \(total) 条"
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
        guard let rawValue = appearancePopup.selectedItem?.representedObject as? String,
              let mode = AppAppearanceMode(rawValue: rawValue) else {
            return
        }
        config.appearanceMode = mode
        onChange(config)
        rebuildUIForAppearanceChange()
        reload(config: config)
    }

    @objc private func accentChanged() {
        guard let rawValue = accentPopup.selectedItem?.representedObject as? String,
              let color = AppAccentColor(rawValue: rawValue) else {
            return
        }
        config.accentColor = color
        onChange(config)
        rebuildUIForAppearanceChange()
        reload(config: config)
    }

    @objc private func densityChanged() {
        guard let rawValue = densityPopup.selectedItem?.representedObject as? String,
              let density = AppInterfaceDensity(rawValue: rawValue) else {
            return
        }
        config.interfaceDensity = density
        onChange(config)
        reload(config: config)
    }

    @objc private func statusIconChanged() {
        guard let rawValue = statusIconPopup.selectedItem?.representedObject as? String,
              let icon = AppStatusBarIcon(rawValue: rawValue) else {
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

    @objc private func systemAppearanceChanged() {
        guard config.appearanceMode == .system else { return }
        rebuildUIForAppearanceChange()
        reload(config: config)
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
        popover.contentSize = NSSize(width: 320, height: 360)
        popover.contentViewController = controller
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

        config.rules.removeAll { $0.bundleID == selectedBundleID }
        self.selectedBundleID = visibleRules.first?.bundleID
        onChange(config)
        reload(config: config)
    }

    @objc private func defaultSourceChanged() {
        let sourceID = defaultPopup.selectedItem?.representedObject as? String
        if let sourceID, !sourceID.isEmpty, let source = inputSources.first(where: { $0.id == sourceID }) {
            config.defaultInputSourceID = source.id
            config.defaultInputSourceName = source.name
        } else {
            config.defaultInputSourceID = nil
            config.defaultInputSourceName = nil
        }
        onChange(config)
    }

    private func updateStatus() {
        if statusMessage.isEmpty {
            statusLabel.stringValue = config.isEnabled ? "" : "已暂停"
            statusLabel.textColor = Style.secondaryText
        } else {
            statusLabel.stringValue = statusMessage
            statusLabel.textColor = .systemOrange
        }
    }

    private func makeCard() -> NSView {
        let card = NSView()
        card.wantsLayer = true
        card.layer?.backgroundColor = Style.card.cgColor
        card.layer?.cornerRadius = 10
        card.layer?.borderColor = Style.stroke.cgColor
        card.layer?.borderWidth = 1
        card.translatesAutoresizingMaskIntoConstraints = false
        styledCards.append(card)
        return card
    }

    private func applyTheme() {
        window?.contentView?.layer?.backgroundColor = Style.background.cgColor
        for card in styledCards {
            card.layer?.backgroundColor = Style.card.cgColor
            card.layer?.borderColor = Style.stroke.cgColor
        }
    }

    private func makeSeparator() -> NSView {
        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false
        separator.heightAnchor.constraint(equalToConstant: 1).isActive = true
        return separator
    }
}
