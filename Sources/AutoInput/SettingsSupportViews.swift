import AppKit

final class FlippedDocumentView: NSView {
    override var isFlipped: Bool { true }
}

@MainActor
final class SettingsSurfaceView: NSView {
    enum Kind {
        case window
        case card
    }

    private let kind: Kind

    init(_ kind: Kind, frame: NSRect = .zero) {
        self.kind = kind
        super.init(frame: frame)
        wantsLayer = true
        if kind == .card {
            layer?.cornerRadius = 12
            layer?.borderWidth = 1
        }
        updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateColors()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    private func updateColors() {
        let appearance = effectiveAppearance
        appearance.performAsCurrentDrawingAppearance {
            switch kind {
            case .window:
                layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
            case .card:
                let background = NSColor.windowBackgroundColor
                let color = SettingsStyle.isDark(appearance)
                    ? background.blended(withFraction: 0.055, of: .white) ?? background
                    : NSColor.controlBackgroundColor
                layer?.backgroundColor = color.cgColor
                layer?.borderColor = NSColor.separatorColor.cgColor
            }
        }
    }
}

@MainActor
final class SettingsNavigationButton: NSButton {
    private var selectionColor: NSColor?

    init(title: String, symbolName: String) {
        super.init(frame: .zero)
        self.title = title
        image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
        imagePosition = .imageLeft
        imageScaling = .scaleNone
        symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        font = .systemFont(ofSize: 13, weight: .medium)
        alignment = .left
        isBordered = false
        setButtonType(.toggle)
        focusRingType = .default
        wantsLayer = true
        layer?.cornerRadius = 7
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 33).isActive = true
        setAccessibilityLabel(title)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateSelection(_ selected: Bool, accentColor: NSColor) {
        state = selected ? .on : .off
        selectionColor = selected ? accentColor : nil
        contentTintColor = selected ? accentColor : .secondaryLabelColor
        attributedTitle = NSAttributedString(
            string: title,
            attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: selected ? .semibold : .medium),
                .foregroundColor: selected ? NSColor.labelColor : NSColor.secondaryLabelColor
            ]
        )
        setAccessibilityValue(selected ? 1 : 0)
        updateSelectionBackground()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateSelectionBackground()
    }

    private func updateSelectionBackground() {
        let appearance = effectiveAppearance
        appearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = selectionColor?
                .withAlphaComponent(SettingsStyle.isDark(appearance) ? 0.27 : 0.13).cgColor
        }
    }
}

final class BadgeView: NSView {
    private let icon = NSImageView()
    private let label = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false

        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.textColor = .secondaryLabelColor

        let stack = NSStackView(views: [icon, label])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setEnabled(_ enabled: Bool) {
        label.stringValue = enabled ? "自动切换已启用" : "自动切换已暂停"
        icon.image = NSImage(
            systemSymbolName: enabled ? "checkmark.circle.fill" : "pause.circle.fill",
            accessibilityDescription: nil
        )
        icon.contentTintColor = enabled ? .systemGreen : .systemOrange
    }
}

final class AccentSwitchControl: NSControl {
    enum SwitchSize {
        case small
        case regular

        var size: NSSize {
            switch self {
            case .small:
                return NSSize(width: 42, height: 24)
            case .regular:
                return NSSize(width: 44, height: 26)
            }
        }
    }

    var isOn: Bool = false {
        didSet {
            setAccessibilityValue(isOn ? 1 : 0)
            needsDisplay = true
        }
    }

    var accentColor: NSColor = .controlAccentColor {
        didSet {
            needsDisplay = true
        }
    }

    private let switchSize: SwitchSize

    init(size: SwitchSize = .regular) {
        self.switchSize = size
        super.init(frame: NSRect(origin: .zero, size: size.size))
        translatesAutoresizingMaskIntoConstraints = false
        setContentHuggingPriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .vertical)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .vertical)
        focusRingType = .default
        setAccessibilityRole(.checkBox)
        setAccessibilityValue(isOn ? 1 : 0)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        switchSize.size
    }

    override var acceptsFirstResponder: Bool {
        isEnabled
    }

    override var focusRingMaskBounds: NSRect { bounds }

    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2).fill()
    }

    override func accessibilityPerformPress() -> Bool {
        guard isEnabled else { return false }
        toggle()
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let size = switchSize.size
        let trackRect = NSRect(
            x: (bounds.width - size.width) / 2,
            y: (bounds.height - size.height) / 2,
            width: size.width,
            height: size.height
        )
        let radius = trackRect.height / 2
        let trackPath = NSBezierPath(roundedRect: trackRect, xRadius: radius, yRadius: radius)
        let offColor = SettingsStyle.isDark(effectiveAppearance)
            ? NSColor(red: 0.26, green: 0.27, blue: 0.30, alpha: 1)
            : NSColor(red: 0.78, green: 0.80, blue: 0.84, alpha: 1)
        let trackColor = isOn ? accentColor : offColor
        trackColor.withAlphaComponent(isEnabled ? 1 : 0.40).setFill()
        trackPath.fill()

        let knobDiameter = trackRect.height - 4
        let knobX = isOn
            ? trackRect.maxX - knobDiameter - 2
            : trackRect.minX + 2
        let knobRect = NSRect(
            x: knobX,
            y: trackRect.minY + 2,
            width: knobDiameter,
            height: knobDiameter
        )

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        shadow.shadowBlurRadius = 2
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.20)
        shadow.set()
        NSColor.white.setFill()
        NSBezierPath(ovalIn: knobRect).fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        toggle()
    }

    override func keyDown(with event: NSEvent) {
        guard event.charactersIgnoringModifiers == " "
            || event.charactersIgnoringModifiers == "\r" else {
            super.keyDown(with: event)
            return
        }
        toggle()
    }

    private func toggle() {
        guard isEnabled else { return }
        isOn.toggle()
        sendAction(action, to: target)
    }
}

final class EmptyRulesView: NSView {
    private let isSearching: Bool

    init(isSearching: Bool) {
        self.isSearching = isSearching
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        build()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func build() {
        let icon = NSImageView()
        icon.image = NSImage(
            systemSymbolName: isSearching ? "magnifyingglass" : "plus.app",
            accessibilityDescription: nil
        )
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 21, weight: .regular)
        icon.contentTintColor = .secondaryLabelColor

        let title = NSTextField(labelWithString: isSearching ? "没有匹配的规则" : "还没有应用规则")
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        title.textColor = .labelColor

        let subtitle = NSTextField(labelWithString: isSearching ? "试试其他应用名或应用标识符。" : "选择「添加应用」来创建规则。")
        subtitle.font = .systemFont(ofSize: 12, weight: .regular)
        subtitle.textColor = .secondaryLabelColor
        subtitle.alignment = .center

        let stack = NSStackView(views: [icon, title, subtitle])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }
}

func appPathForBundleID(_ bundleID: String) -> String? {
    NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)?.path
}
