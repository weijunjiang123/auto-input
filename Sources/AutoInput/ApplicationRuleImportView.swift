import AppKit
import AutoInputCore

@MainActor
final class ApplicationRuleImportView {
    let view: NSScrollView
    private let rows: [Row]

    var choices: [ApplicationRuleImportPlan.Choice] {
        rows.map(\.choice)
    }

    init(plan: ApplicationRuleImportPlan, sources: [InputSourceDescriptor]) {
        rows = plan.entries.map { Row(entry: $0, sources: sources) }
        view = NSScrollView(frame: NSRect(x: 0, y: 0, width: 504, height: CGFloat(min(286, max(78, rows.count * 64 + 12)))))
        view.hasVerticalScroller = true
        view.autohidesScrollers = true
        view.borderType = .bezelBorder
        view.drawsBackground = false

        let document = FlippedDocumentView()
        document.translatesAutoresizingMaskIntoConstraints = false
        view.documentView = document
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        stack.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(stack)
        NSLayoutConstraint.activate([
            document.widthAnchor.constraint(equalTo: view.contentView.widthAnchor),
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            stack.topAnchor.constraint(equalTo: document.topAnchor),
            stack.bottomAnchor.constraint(equalTo: document.bottomAnchor)
        ])
        for row in rows {
            stack.addArrangedSubview(row.view)
            row.view.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -20).isActive = true
        }
    }

    @MainActor
    private final class Row {
        let view: NSStackView
        private let policy: NSPopUpButton?
        private let sourcePicker: NSPopUpButton?
        private let sources: [InputSourceDescriptor]

        var choice: ApplicationRuleImportPlan.Choice {
            let selected = (sourcePicker?.indexOfSelectedItem ?? 0) - 1
            return ApplicationRuleImportPlan.Choice(
                replaceExisting: policy?.indexOfSelectedItem == 1,
                replacementSourceID: sources.indices.contains(selected) ? sources[selected].id : nil
            )
        }

        init(entry: ApplicationRuleImportPlan.Entry, sources: [InputSourceDescriptor]) {
            self.sources = sources
            let title = SettingsViewFactory.label(entry.item.title, size: 13, weight: .semibold)
            let status = (entry.hasConflict ? "与本机冲突" : "新增") + (entry.missingSource ? " · 缺少输入法" : "")
            let detailText: String
            if let existing = entry.existingItem {
                detailText = "本机：\(existing.description) · 文件：\(entry.item.description)"
            } else {
                detailText = "文件：\(entry.item.description)"
            }
            let subtitle = SettingsViewFactory.label(status, size: 12, color: SettingsStyle.secondaryText)
            let detail = SettingsViewFactory.label(detailText, size: 12, color: SettingsStyle.secondaryText)
            for label in [title, subtitle, detail] {
                label.lineBreakMode = .byTruncatingTail
                label.toolTip = label.stringValue
            }
            if case .application(let rule) = entry.item {
                title.toolTip = "\(rule.appName) · \(rule.bundleID)"
            }
            let text = NSStackView(views: [title, subtitle, detail])
            text.orientation = .vertical
            text.alignment = .leading
            text.spacing = 3
            text.widthAnchor.constraint(greaterThanOrEqualToConstant: 190).isActive = true
            text.setHuggingPriority(.defaultLow, for: .horizontal)
            for label in [title, subtitle, detail] {
                label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
                label.widthAnchor.constraint(lessThanOrEqualTo: text.widthAnchor).isActive = true
            }

            view = NSStackView(views: [text])
            view.distribution = .fill
            view.alignment = .centerY
            view.spacing = 8
            view.heightAnchor.constraint(greaterThanOrEqualToConstant: 42).isActive = true

            if entry.hasConflict {
                let popup = NSPopUpButton()
                popup.addItems(withTitles: ["保留本机", "覆盖本机"])
                popup.setAccessibilityLabel("\(entry.item.title)的冲突处理")
                popup.widthAnchor.constraint(equalToConstant: 105).isActive = true
                view.addArrangedSubview(popup)
                policy = popup
            } else {
                policy = nil
            }
            if entry.missingSource {
                let popup = NSPopUpButton()
                popup.addItem(withTitle: "跳过此项")
                for source in sources {
                    let item = NSMenuItem(title: source.name, action: nil, keyEquivalent: "")
                    popup.menu?.addItem(item)
                }
                popup.setAccessibilityLabel("\(entry.item.title)的替代输入法")
                popup.widthAnchor.constraint(equalToConstant: 142).isActive = true
                view.addArrangedSubview(popup)
                sourcePicker = popup
            } else {
                sourcePicker = nil
            }
        }
    }
}
