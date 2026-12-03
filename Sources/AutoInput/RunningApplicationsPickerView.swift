import AppKit
import AutoInputCore

final class RunningApplicationsPickerView: NSView, NSTableViewDataSource, NSTableViewDelegate {
    private enum Layout {
        static let width: CGFloat = 320
        static let inset: CGFloat = 16
        static let rowHeight: CGFloat = 37
        static let visibleRows = 6
    }

    private let applications: [RunningApplicationCandidate]
    private let onSelect: (RunningApplicationCandidate) -> Void
    private let onChooseFile: () -> Void
    private let table = ApplicationPickerTableView()
    private lazy var chooseFileButton = NSButton(
        title: "浏览应用文件…",
        target: self,
        action: #selector(chooseFileClicked)
    )

    init(
        applications: [RunningApplicationCandidate],
        onSelect: @escaping (RunningApplicationCandidate) -> Void,
        onChooseFile: @escaping () -> Void
    ) {
        self.applications = applications
        self.onSelect = onSelect
        self.onChooseFile = onChooseFile

        let rowCount = CGFloat(min(applications.count, Layout.visibleRows))
        let height = applications.isEmpty ? 212 : 116 + rowCount * Layout.rowHeight
        super.init(frame: NSRect(x: 0, y: 0, width: Layout.width, height: height))
        build()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }

        let firstResponder: NSView = applications.isEmpty ? chooseFileButton : table
        window.initialFirstResponder = firstResponder
        window.makeFirstResponder(firstResponder)
    }

    private func build() {
        let title = SettingsViewFactory.label("添加应用", size: 16, weight: .semibold)
        let subtitle = SettingsViewFactory.label(
            "选择正在运行的应用",
            size: 12,
            color: .secondaryLabelColor
        )
        let header = NSStackView(views: applications.isEmpty ? [title] : [title, subtitle])
        header.orientation = .vertical
        header.alignment = .leading
        header.spacing = 3

        let body = applications.isEmpty ? makeEmptyState() : makeApplicationsList()
        let separator = SettingsViewFactory.separator()

        chooseFileButton.image = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
        chooseFileButton.imagePosition = .imageLeading
        chooseFileButton.bezelStyle = .rounded
        chooseFileButton.keyEquivalent = "o"
        chooseFileButton.keyEquivalentModifierMask = .command

        for view in [header, body, separator, chooseFileButton] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }

        NSLayoutConstraint.activate([
            header.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Layout.inset),
            header.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Layout.inset),
            header.topAnchor.constraint(equalTo: topAnchor, constant: 14),

            body.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            body.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            body.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 8),
            body.bottomAnchor.constraint(equalTo: separator.topAnchor, constant: -8),

            separator.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Layout.inset),
            separator.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Layout.inset),
            separator.bottomAnchor.constraint(equalTo: chooseFileButton.topAnchor, constant: -9),

            chooseFileButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Layout.inset),
            chooseFileButton.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
        ])

        if !applications.isEmpty {
            let shortcut = SettingsViewFactory.label("回车添加", size: 11, color: .secondaryLabelColor)
            shortcut.translatesAutoresizingMaskIntoConstraints = false
            addSubview(shortcut)
            NSLayoutConstraint.activate([
                shortcut.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Layout.inset),
                shortcut.centerYAnchor.constraint(equalTo: chooseFileButton.centerYAnchor),
                shortcut.trailingAnchor.constraint(lessThanOrEqualTo: chooseFileButton.leadingAnchor, constant: -12)
            ])
            table.nextKeyView = chooseFileButton
            chooseFileButton.nextKeyView = table
        }
    }

    private func makeApplicationsList() -> NSView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Application"))
        column.title = "应用名称"
        table.addTableColumn(column)
        table.headerView = nil
        table.style = .inset
        table.backgroundColor = .clear
        table.rowSizeStyle = .custom
        table.rowHeight = Layout.rowHeight
        table.intercellSpacing = .zero
        table.allowsColumnReordering = false
        table.allowsColumnResizing = false
        table.allowsTypeSelect = true
        table.autoresizingMask = [.width]
        table.setAccessibilityLabel("正在运行的应用")
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(selectClickedApplication(_:))
        table.onActivate = { [weak self] row in
            self?.selectApplication(at: row)
        }

        scrollView.documentView = table
        return scrollView
    }

    private func makeEmptyState() -> NSView {
        let image = NSImageView()
        image.image = NSImage(
            systemSymbolName: "macwindow",
            accessibilityDescription: nil
        )?.withSymbolConfiguration(.init(pointSize: 25, weight: .regular))
        image.contentTintColor = .secondaryLabelColor
        image.setAccessibilityElement(false)

        let title = SettingsViewFactory.label("没有可添加的运行中应用", size: 13, weight: .semibold)
        let subtitle = SettingsViewFactory.label("可从磁盘选择其他应用。", size: 12, color: .secondaryLabelColor)
        let labels = NSStackView(views: [image, title, subtitle])
        labels.orientation = .vertical
        labels.alignment = .centerX
        labels.spacing = 5
        labels.setCustomSpacing(8, after: image)
        labels.translatesAutoresizingMaskIntoConstraints = false

        let container = NSView()
        container.addSubview(labels)
        NSLayoutConstraint.activate([
            labels.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            labels.centerYAnchor.constraint(equalTo: container.centerYAnchor)
        ])
        return container
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        applications.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("ApplicationCell")
        let cell = tableView.makeView(withIdentifier: identifier, owner: nil) as? ApplicationPickerCell
            ?? ApplicationPickerCell()
        cell.identifier = identifier
        cell.configure(for: applications[row])
        return cell
    }

    func tableView(_ tableView: NSTableView, typeSelectStringFor tableColumn: NSTableColumn?, row: Int) -> String? {
        applications[row].appName
    }

    func tableView(_ tableView: NSTableView, didAdd rowView: NSTableRowView, forRow row: Int) {
        rowView.setAccessibilityCustomActions([
            NSAccessibilityCustomAction(name: "添加到规则") { [weak self] in
                guard let self else { return false }
                selectApplication(at: row)
                return true
            }
        ])
    }

    @objc private func selectClickedApplication(_ sender: NSTableView) {
        selectApplication(at: sender.clickedRow)
    }

    private func selectApplication(at row: Int) {
        guard applications.indices.contains(row) else { return }
        onSelect(applications[row])
    }

    @objc private func chooseFileClicked() {
        onChooseFile()
    }
}

private final class ApplicationPickerTableView: NSTableView {
    var onActivate: ((Int) -> Void)?

    override func keyDown(with event: NSEvent) {
        // Return and keypad Enter activate. Space remains part of type selection.
        if [36, 76].contains(event.keyCode), selectedRow >= 0 {
            if !event.isARepeat {
                onActivate?(selectedRow)
            }
            return
        }
        super.keyDown(with: event)
    }
}

private final class ApplicationPickerCell: NSTableCellView {
    private let icon = NSImageView()
    private let name = SettingsViewFactory.label("", size: 13, weight: .medium)
    private var isHovered = false {
        didSet { needsDisplay = true }
    }

    init() {
        super.init(frame: .zero)

        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.setAccessibilityElement(false)
        name.lineBreakMode = .byTruncatingTail
        name.maximumNumberOfLines = 1
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        icon.translatesAutoresizingMaskIntoConstraints = false
        name.translatesAutoresizingMaskIntoConstraints = false
        addSubview(icon)
        addSubview(name)
        imageView = icon
        textField = name
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .cursorUpdate, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))

        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 22),
            icon.heightAnchor.constraint(equalToConstant: 22),

            name.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 9),
            name.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            name.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard isHovered, backgroundStyle != .emphasized else { return }

        let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        NSColor.selectedContentBackgroundColor.withAlphaComponent(isDark ? 0.25 : 0.13).setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 0, dy: 2), xRadius: 7, yRadius: 7).fill()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    override func cursorUpdate(with event: NSEvent) {
        NSCursor.pointingHand.set()
    }

    func configure(for application: RunningApplicationCandidate) {
        isHovered = false
        name.stringValue = application.appName
        toolTip = application.bundleID

        if let path = appPathForBundleID(application.bundleID) {
            icon.image = NSWorkspace.shared.icon(forFile: path)
        } else {
            icon.image = NSImage(systemSymbolName: "app", accessibilityDescription: nil)
        }
    }
}
