import AppKit
import AutoInputCore

final class RuleRowView: NSView {
    enum Layout {
        static let listInset: CGFloat = 5
        static let iconInset: CGFloat = 13
        static let punctuationInset: CGFloat = 34
        static let inputWidth: CGFloat = 164
        static let inputOffset: CGFloat = inputWidth + 36
    }

    private let rule: AppInputRule
    private let inputSources: [InputSourceDescriptor]
    private let accentColor: NSColor
    private let onSelect: () -> Void
    private let onInputSourceChange: (AppInputRuleSelection) -> Void
    private let onPunctuationChange: (Bool) -> Void
    private let keepCurrentItem = NSMenuItem(title: "保持当前输入法", action: nil, keyEquivalent: "")
    private let rememberLastItem = NSMenuItem(title: "记住上次使用", action: nil, keyEquivalent: "")
    private var isSelected = false

    var bundleID: String { rule.bundleID }

    init(
        rule: AppInputRule,
        inputSources: [InputSourceDescriptor],
        isSelected: Bool,
        density: AppInterfaceDensity,
        accentColor: AppAccentColor,
        onSelect: @escaping () -> Void,
        onInputSourceChange: @escaping (AppInputRuleSelection) -> Void,
        onPunctuationChange: @escaping (Bool) -> Void
    ) {
        self.rule = rule
        self.inputSources = inputSources
        self.accentColor = SettingsStyle.accentColor(for: accentColor)
        self.onSelect = onSelect
        self.onInputSourceChange = onInputSourceChange
        self.onPunctuationChange = onPunctuationChange
        super.init(frame: .zero)
        build(density: density)
        setSelected(isSelected)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setSelected(_ selected: Bool) {
        isSelected = selected
        setAccessibilitySelected(selected)
        updateSelectionBackground()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateSelectionBackground()
    }

    private func updateSelectionBackground() {
        let appearance = effectiveAppearance
        appearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = isSelected
                ? accentColor.withAlphaComponent(SettingsStyle.isDark(appearance) ? 0.22 : 0.11).cgColor
                : nil
        }
    }

    override var acceptsFirstResponder: Bool { true }
    override var focusRingMaskBounds: NSRect { bounds }

    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).fill()
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        onSelect()
    }

    override func keyDown(with event: NSEvent) {
        guard event.charactersIgnoringModifiers == " " else {
            super.keyDown(with: event)
            return
        }
        onSelect()
    }

    private func build(density: AppInterfaceDensity) {
        wantsLayer = true
        layer?.cornerRadius = 7
        focusRingType = .default
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: density == .compact ? 36 : 46).isActive = true
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(rule.appName)

        let icon = NSImageView()
        if let path = appPathForBundleID(rule.bundleID) {
            icon.image = NSWorkspace.shared.icon(forFile: path)
        } else {
            icon.image = NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil)
            icon.contentTintColor = .secondaryLabelColor
        }
        icon.imageScaling = .scaleProportionallyUpOrDown

        let name = SettingsViewFactory.label(rule.appName, size: 13, weight: .medium)
        name.lineBreakMode = .byTruncatingTail
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        name.toolTip = "\(rule.appName) · \(rule.bundleID)"

        let popup = makeInputSourcePopup()
        let punctuation = AccentSwitchControl(size: .small)
        punctuation.isOn = rule.forceEnglishPunctuation
        punctuation.isEnabled = rule.mode == .fixed
        punctuation.accentColor = accentColor
        punctuation.target = self
        punctuation.action = #selector(punctuationChanged(_:))
        punctuation.toolTip = "使用英文标点"
        punctuation.setAccessibilityLabel("\(rule.appName)使用英文标点")

        for view in [icon, name, popup, punctuation] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
            view.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
        }

        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Layout.iconInset),
            icon.widthAnchor.constraint(equalToConstant: 23),
            icon.heightAnchor.constraint(equalToConstant: 23),

            name.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 9),
            name.trailingAnchor.constraint(lessThanOrEqualTo: popup.leadingAnchor, constant: -10),

            popup.leadingAnchor.constraint(equalTo: punctuation.centerXAnchor, constant: -Layout.inputOffset),
            popup.widthAnchor.constraint(equalToConstant: Layout.inputWidth),

            punctuation.centerXAnchor.constraint(equalTo: trailingAnchor, constant: -Layout.punctuationInset)
        ])
    }

    private func makeInputSourcePopup() -> NSPopUpButton {
        let popup = NSPopUpButton()
        popup.controlSize = .small
        keepCurrentItem.toolTip = "跳过默认输入法，保留当前输入法和标点"
        popup.menu?.addItem(keepCurrentItem)
        rememberLastItem.toolTip = "在此次运行期间记住此应用最后使用的输入法"
        popup.menu?.addItem(rememberLastItem)
        for source in inputSources {
            let item = NSMenuItem(title: source.name, action: nil, keyEquivalent: "")
            item.representedObject = source.id
            popup.menu?.addItem(item)
        }
        if rule.mode == .keepCurrent {
            popup.select(keepCurrentItem)
        } else if rule.mode == .rememberLast {
            popup.select(rememberLastItem)
        } else if let item = popup.itemArray.first(where: { $0.representedObject as? String == rule.inputSourceID }) {
            popup.select(item)
        } else {
            let item = NSMenuItem(title: "\(rule.inputSourceName)（不可用）", action: nil, keyEquivalent: "")
            popup.menu?.insertItem(item, at: 0)
            popup.select(item)
        }
        popup.target = self
        popup.action = #selector(inputSourceChanged(_:))
        popup.toolTip = "为 \(rule.appName) 选择输入法。「保持当前输入法」会跳过默认输入法。"
        popup.setAccessibilityLabel("\(rule.appName)的输入法")
        return popup
    }

    @objc private func inputSourceChanged(_ sender: NSPopUpButton) {
        guard let item = sender.selectedItem else { return }
        if let id = item.representedObject as? String {
            guard let source = inputSources.first(where: { $0.id == id }) else { return }
            onInputSourceChange(.fixed(source))
        } else if item === keepCurrentItem {
            onInputSourceChange(.keepCurrent)
        } else if item === rememberLastItem {
            onInputSourceChange(.rememberLast)
        }
    }

    @objc private func punctuationChanged(_ sender: AccentSwitchControl) {
        onPunctuationChange(sender.isOn)
    }
}
