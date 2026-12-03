import AppKit

@MainActor
enum SettingsViewFactory {
    static func label(
        _ text: String,
        size: CGFloat,
        weight: NSFont.Weight = .regular,
        color: NSColor = SettingsStyle.text
    ) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = color
        return label
    }

    static func iconButton(
        symbolName: String,
        accessibilityDescription: String,
        toolTip: String,
        target: AnyObject,
        action: Selector,
        accentColor: NSColor
    ) -> NSButton {
        let button = NSButton(title: "", target: target, action: action)
        configureIconButton(
            button,
            symbolName: symbolName,
            accessibilityDescription: accessibilityDescription,
            toolTip: toolTip,
            accentColor: accentColor
        )
        return button
    }

    static func configureIconButton(
        _ button: NSButton,
        symbolName: String,
        accessibilityDescription: String,
        toolTip: String,
        accentColor: NSColor
    ) {
        button.title = ""
        button.image = NSImage(
            systemSymbolName: symbolName,
            accessibilityDescription: accessibilityDescription
        )
        button.imagePosition = .imageOnly
        button.bezelStyle = .rounded
        button.controlSize = .large
        button.contentTintColor = accentColor
        button.toolTip = toolTip
        button.setAccessibilityLabel(accessibilityDescription)
        button.translatesAutoresizingMaskIntoConstraints = false
    }

    static func actionButton(
        title: String,
        symbolName: String,
        accessibilityDescription: String? = nil,
        target: AnyObject,
        action: Selector,
        accentColor: NSColor
    ) -> NSButton {
        let button = NSButton(title: title, target: target, action: action)
        button.image = NSImage(
            systemSymbolName: symbolName,
            accessibilityDescription: accessibilityDescription ?? title
        )
        button.imagePosition = .imageLeft
        button.bezelStyle = .rounded
        button.controlSize = .large
        button.contentTintColor = accentColor
        button.setAccessibilityLabel(accessibilityDescription ?? title)
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }

    static func separator(height: CGFloat = 1) -> NSBox {
        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false
        separator.heightAnchor.constraint(equalToConstant: height).isActive = true
        return separator
    }
}
