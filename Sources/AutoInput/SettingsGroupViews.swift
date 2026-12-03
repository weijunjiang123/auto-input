import AppKit

@MainActor
final class SettingsGroupView: NSView {
    private let card = SettingsSurfaceView(.card)

    init(title: String, rows: [NSView]) {
        super.init(frame: .zero)
        build(title: title, rows: rows)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func build(title: String, rows: [NSView]) {
        translatesAutoresizingMaskIntoConstraints = false
        card.translatesAutoresizingMaskIntoConstraints = false

        let heading = SettingsViewFactory.label(title, size: 13, weight: .semibold)
        heading.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        addSubview(heading)
        addSubview(card)

        for (index, row) in rows.enumerated() {
            if index > 0 {
                let separator = SettingsViewFactory.separator()
                let inset = NSStackView(views: [separator])
                inset.orientation = .vertical
                inset.alignment = .leading
                inset.edgeInsets = NSEdgeInsets(top: 0, left: 48, bottom: 0, right: 13)
                separator.widthAnchor.constraint(equalTo: inset.widthAnchor, constant: -61).isActive = true
                stack.addArrangedSubview(inset)
                inset.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            }
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }

        NSLayoutConstraint.activate([
            heading.topAnchor.constraint(equalTo: topAnchor),
            heading.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 3),
            card.leadingAnchor.constraint(equalTo: leadingAnchor),
            card.trailingAnchor.constraint(equalTo: trailingAnchor),
            card.topAnchor.constraint(equalTo: heading.bottomAnchor, constant: 7),
            card.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 1),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -1),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 1),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -1)
        ])
    }
}

@MainActor
final class SettingsRowView: NSView {
    private let icon = NSImageView()
    private let control: NSView

    init(
        symbolName: String,
        title: String,
        subtitle: String,
        control: NSView,
        accentColor: NSColor
    ) {
        self.control = control
        super.init(frame: .zero)
        build(symbolName: symbolName, title: title, subtitle: subtitle)
        updateAccentColor(accentColor)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateAccentColor(_ accentColor: NSColor) {
        icon.contentTintColor = accentColor
        (control as? NSButton)?.contentTintColor = accentColor
    }

    private func build(symbolName: String, title: String, subtitle: String) {
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 51).isActive = true

        icon.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        icon.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = SettingsViewFactory.label(title, size: 13, weight: .medium)
        let subtitleLabel = SettingsViewFactory.label(subtitle, size: 12, color: SettingsStyle.secondaryText)
        subtitleLabel.lineBreakMode = .byTruncatingTail

        let textStack = NSStackView(views: [titleLabel, subtitleLabel])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 3
        textStack.translatesAutoresizingMaskIntoConstraints = false

        control.translatesAutoresizingMaskIntoConstraints = false
        if let control = control as? NSControl {
            control.setAccessibilityLabel(title)
        }

        addSubview(icon)
        addSubview(textStack)
        addSubview(control)

        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 24),
            icon.heightAnchor.constraint(equalToConstant: 24),

            textStack.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 10),
            textStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: control.leadingAnchor, constant: -14),

            control.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            control.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }
}
