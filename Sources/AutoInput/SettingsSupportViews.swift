import AppKit

final class FlippedDocumentView: NSView {
    override var isFlipped: Bool { true }
}

final class BadgeView: NSView {
    private let label = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 8
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 20).isActive = true
        widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true

        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            label.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setEnabled(_ enabled: Bool) {
        label.stringValue = enabled ? "已启用" : "已暂停"
        label.textColor = enabled ? NSColor.systemGreen : NSColor.systemOrange
        layer?.backgroundColor = (enabled ? NSColor.systemGreen : NSColor.systemOrange)
            .withAlphaComponent(0.15)
            .cgColor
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
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        switchSize.size
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let trackRect = NSRect(origin: .zero, size: switchSize.size)
            .insetBy(dx: 0, dy: max(0, (bounds.height - switchSize.size.height) / 2))
        let radius = trackRect.height / 2
        let trackPath = NSBezierPath(roundedRect: trackRect, xRadius: radius, yRadius: radius)
        let offColor = SettingsStyle.isDark
            ? NSColor(red: 0.26, green: 0.27, blue: 0.30, alpha: 1)
            : NSColor(red: 0.78, green: 0.80, blue: 0.84, alpha: 1)
        (isOn ? accentColor : offColor).setFill()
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
        icon.contentTintColor = SettingsStyle.emptyIcon

        let title = NSTextField(labelWithString: isSearching ? "没有匹配的规则" : "还没有应用规则")
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        title.textColor = SettingsStyle.emptyText

        let subtitle = NSTextField(labelWithString: isSearching ? "换个关键词试试" : "点击 + 添加应用")
        subtitle.font = .systemFont(ofSize: 12, weight: .regular)
        subtitle.textColor = SettingsStyle.emptySecondaryText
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
