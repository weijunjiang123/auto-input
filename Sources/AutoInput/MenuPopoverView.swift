import AppKit
import AutoInputCore

@MainActor
struct StatusMenuModel {
    var isEnabled: Bool
    var defaultInputSourceName: String
    var accentColor: AppAccentColor
}

@MainActor
final class StatusMenuPopoverView: NSView {
    private enum Layout {
        static let width: CGFloat = 272
        static let inset: CGFloat = 10
    }

    private var model: StatusMenuModel
    private let onEnabledChange: (Bool) -> Void
    private let onAddCurrentApplication: () -> Void
    private let onRefreshInputSources: () -> Void
    private let onCheckForUpdates: () -> Void
    private let onOpenRules: () -> Void
    private let onOpenSettings: () -> Void
    private let onQuit: () -> Void
    private let enabledSwitch = AccentSwitchControl(size: .small)
    private let headerIcon = NSImageView()
    private let stateLabel = SettingsViewFactory.label("", size: 12, color: SettingsStyle.secondaryText)
    private let sourceLabel = SettingsViewFactory.label("", size: 12, weight: .medium)
    private var actionRows: [MenuActionRow] = []

    private var accentColor: NSColor {
        SettingsStyle.accentColor(for: model.accentColor)
    }

    init(
        model: StatusMenuModel,
        onEnabledChange: @escaping (Bool) -> Void,
        onAddCurrentApplication: @escaping () -> Void,
        onRefreshInputSources: @escaping () -> Void,
        onCheckForUpdates: @escaping () -> Void,
        onOpenRules: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.model = model
        self.onEnabledChange = onEnabledChange
        self.onAddCurrentApplication = onAddCurrentApplication
        self.onRefreshInputSources = onRefreshInputSources
        self.onCheckForUpdates = onCheckForUpdates
        self.onOpenRules = onOpenRules
        self.onOpenSettings = onOpenSettings
        self.onQuit = onQuit
        super.init(frame: .zero)
        build()
        update(model: model)
        setFrameSize(fittingSize)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(model: StatusMenuModel) {
        self.model = model
        let accent = accentColor
        enabledSwitch.isOn = model.isEnabled
        enabledSwitch.accentColor = accent
        headerIcon.contentTintColor = accent
        stateLabel.stringValue = model.isEnabled ? "自动切换已启用" : "自动切换已暂停"
        sourceLabel.stringValue = model.defaultInputSourceName
        sourceLabel.toolTip = model.defaultInputSourceName
        for row in actionRows {
            row.updateAccentColor(accent)
        }
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        super.updateLayer()
        let workspace = NSWorkspace.shared
        let needsSolidBackground = workspace.accessibilityDisplayShouldReduceTransparency
            || workspace.accessibilityDisplayShouldIncreaseContrast
        let opacity: CGFloat = needsSolidBackground ? 1 : 0.94
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(opacity).cgColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.initialFirstResponder = enabledSwitch
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if modifiers == .command {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case ",":
                onOpenSettings()
                return true
            case "q":
                onQuit()
                return true
            default:
                break
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    private func build() {
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 3
        stack.edgeInsets = NSEdgeInsets(top: 12, left: Layout.inset, bottom: 9, right: Layout.inset)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: Layout.width),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])

        stack.addArrangedSubview(makeHeader())
        stack.addArrangedSubview(makeDefaultSourceRow())
        stack.addArrangedSubview(SettingsViewFactory.separator())

        addActionRow(to: stack, title: "添加当前应用", symbol: "plus.app", isPrimary: true, action: onAddCurrentApplication)
        addActionRow(to: stack, title: "规则管理", symbol: "list.bullet.rectangle", action: onOpenRules)
        stack.addArrangedSubview(SettingsViewFactory.separator())
        addActionRow(to: stack, title: "设置…", symbol: "gearshape", shortcut: "⌘,", action: onOpenSettings)
        addActionRow(to: stack, title: "刷新输入法", symbol: "arrow.clockwise", action: onRefreshInputSources)
        addActionRow(to: stack, title: "检查更新…", symbol: "arrow.down.circle", action: onCheckForUpdates)
        stack.addArrangedSubview(SettingsViewFactory.separator())
        addActionRow(to: stack, title: "退出 AutoInput", symbol: "power", shortcut: "⌘Q", action: onQuit)

        for view in stack.arrangedSubviews {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -2 * Layout.inset).isActive = true
        }

        var previousControl: NSView = enabledSwitch
        for row in actionRows {
            previousControl.nextKeyView = row
            previousControl = row
        }
        previousControl.nextKeyView = enabledSwitch
    }

    private func makeHeader() -> NSView {
        let view = NSView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.heightAnchor.constraint(equalToConstant: 43).isActive = true

        headerIcon.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: nil)
        headerIcon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 21, weight: .medium)
        headerIcon.translatesAutoresizingMaskIntoConstraints = false

        let title = SettingsViewFactory.label("AutoInput", size: 16, weight: .semibold)
        let heading = NSStackView(views: [title, stateLabel])
        heading.orientation = .vertical
        heading.alignment = .leading
        heading.spacing = 2
        heading.translatesAutoresizingMaskIntoConstraints = false

        enabledSwitch.target = self
        enabledSwitch.action = #selector(enabledSwitchChanged)
        enabledSwitch.setAccessibilityLabel("自动切换输入法")

        view.addSubview(headerIcon)
        view.addSubview(heading)
        view.addSubview(enabledSwitch)

        NSLayoutConstraint.activate([
            headerIcon.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            headerIcon.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            headerIcon.widthAnchor.constraint(equalToConstant: 26),
            headerIcon.heightAnchor.constraint(equalToConstant: 24),

            heading.leadingAnchor.constraint(equalTo: headerIcon.trailingAnchor, constant: 9),
            heading.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            heading.trailingAnchor.constraint(lessThanOrEqualTo: enabledSwitch.leadingAnchor, constant: -12),

            enabledSwitch.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -7),
            enabledSwitch.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])

        return view
    }

    private func makeDefaultSourceRow() -> NSView {
        let view = NSView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.heightAnchor.constraint(equalToConstant: 28).isActive = true

        let title = SettingsViewFactory.label("默认输入法", size: 12, color: SettingsStyle.secondaryText)
        title.translatesAutoresizingMaskIntoConstraints = false
        title.setContentCompressionResistancePriority(.required, for: .horizontal)

        sourceLabel.lineBreakMode = .byTruncatingTail
        sourceLabel.alignment = .right
        sourceLabel.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(title)
        view.addSubview(sourceLabel)

        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            title.centerYAnchor.constraint(equalTo: view.centerYAnchor),

            sourceLabel.leadingAnchor.constraint(greaterThanOrEqualTo: title.trailingAnchor, constant: 12),
            sourceLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            sourceLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])

        return view
    }

    private func addActionRow(
        to stack: NSStackView,
        title: String,
        symbol: String,
        shortcut: String? = nil,
        isPrimary: Bool = false,
        action: @escaping () -> Void
    ) {
        let row = MenuActionRow(
            title: title,
            symbol: symbol,
            shortcut: shortcut,
            isPrimary: isPrimary,
            accentColor: accentColor,
            action: action
        )
        actionRows.append(row)
        stack.addArrangedSubview(row)
    }

    @objc private func enabledSwitchChanged() {
        onEnabledChange(enabledSwitch.isOn)
    }
}

@MainActor
private final class MenuActionRow: NSControl {
    private let actionHandler: () -> Void
    private let isPrimary: Bool
    private let icon = NSImageView()
    private var accentColor: NSColor
    private var trackingArea: NSTrackingArea?
    private var isHovered = false
    private var isTrackingPress = false

    init(
        title: String,
        symbol: String,
        shortcut: String?,
        isPrimary: Bool,
        accentColor: NSColor,
        action: @escaping () -> Void
    ) {
        self.actionHandler = action
        self.isPrimary = isPrimary
        self.accentColor = accentColor
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(title)
        build(title: title, symbol: symbol, shortcut: shortcut)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateAccentColor(_ color: NSColor) {
        accentColor = color
        if isPrimary {
            icon.contentTintColor = color
        }
        setHovered(isHovered)
    }

    private func build(title: String, symbol: String, shortcut: String?) {
        wantsLayer = true
        layer?.cornerRadius = 6
        focusRingType = .exterior
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 28).isActive = true

        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        icon.contentTintColor = isPrimary ? accentColor : SettingsStyle.secondaryText
        icon.translatesAutoresizingMaskIntoConstraints = false

        let label = SettingsViewFactory.label(title, size: 13, weight: isPrimary ? .semibold : .regular)
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false

        addSubview(icon)
        addSubview(label)

        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 16),
            icon.heightAnchor.constraint(equalToConstant: 16),

            label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 9),
            label.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])

        if let shortcut {
            let hint = SettingsViewFactory.label(shortcut, size: 12, color: SettingsStyle.secondaryText)
            hint.translatesAutoresizingMaskIntoConstraints = false
            addSubview(hint)

            NSLayoutConstraint.activate([
                label.trailingAnchor.constraint(lessThanOrEqualTo: hint.leadingAnchor, constant: -8),
                hint.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
                hint.centerYAnchor.constraint(equalTo: centerYAnchor)
            ])
        } else {
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8).isActive = true
        }
    }

    override func updateTrackingAreas() {
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let nextArea = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        trackingArea = nextArea
        addTrackingArea(nextArea)
        super.updateTrackingAreas()
    }

    override func mouseEntered(with event: NSEvent) {
        setHovered(true)
    }

    override func mouseExited(with event: NSEvent) {
        setHovered(false)
    }

    override func mouseDown(with event: NSEvent) {
        isTrackingPress = true
        setHovered(true)
    }

    override func mouseDragged(with event: NSEvent) {
        setHovered(bounds.contains(convert(event.locationInWindow, from: nil)))
    }

    override func mouseUp(with event: NSEvent) {
        let didPress = isTrackingPress
        isTrackingPress = false
        setHovered(bounds.contains(convert(event.locationInWindow, from: nil)))
        if didPress && isHovered {
            actionHandler()
        }
    }

    override var acceptsFirstResponder: Bool { true }

    override var focusRingMaskBounds: NSRect { bounds.insetBy(dx: 1, dy: 1) }

    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: focusRingMaskBounds, xRadius: 5, yRadius: 5).fill()
    }

    override func keyDown(with event: NSEvent) {
        guard event.charactersIgnoringModifiers == " "
            || event.charactersIgnoringModifiers == "\r" else {
            super.keyDown(with: event)
            return
        }
        actionHandler()
    }

    override func accessibilityPerformPress() -> Bool {
        actionHandler()
        return true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        setHovered(isHovered)
    }

    private func setHovered(_ hovered: Bool) {
        isHovered = hovered
        guard hovered else {
            layer?.backgroundColor = nil
            return
        }

        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let hoverOpacity: CGFloat = isDark ? 0.22 : 0.12
        let pressedOpacity: CGFloat = isDark ? 0.32 : 0.21
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = accentColor.withAlphaComponent(isTrackingPress ? pressedOpacity : hoverOpacity).cgColor
        }
    }
}
