import AppKit
import AutoInputCore

struct SettingsPopupOption<Value: RawRepresentable> where Value.RawValue == String {
    let title: String
    let value: Value
}

@MainActor
enum SettingsPopupOptions {
    static let appearance: [SettingsPopupOption<AppAppearanceMode>] = [
        SettingsPopupOption(title: "跟随系统", value: .system),
        SettingsPopupOption(title: "浅色", value: .light),
        SettingsPopupOption(title: "深色", value: .dark)
    ]

    static let accent: [SettingsPopupOption<AppAccentColor>] = [
        SettingsPopupOption(title: "跟随系统", value: .system),
        SettingsPopupOption(title: "蓝色", value: .blue),
        SettingsPopupOption(title: "绿色", value: .green),
        SettingsPopupOption(title: "橙色", value: .orange),
        SettingsPopupOption(title: "粉色", value: .pink)
    ]

    static let density: [SettingsPopupOption<AppInterfaceDensity>] = [
        SettingsPopupOption(title: "舒适", value: .comfortable),
        SettingsPopupOption(title: "紧凑", value: .compact)
    ]

    static let statusIcon: [SettingsPopupOption<AppStatusBarIcon>] = [
        SettingsPopupOption(title: "键盘", value: .keyboard),
        SettingsPopupOption(title: "闪光", value: .sparkles),
        SettingsPopupOption(title: "文字", value: .text)
    ]
}

@MainActor
extension NSPopUpButton {
    func configureForSettings(target: AnyObject, action: Selector, toolTip: String) {
        self.target = target
        self.action = action
        self.controlSize = .large
        self.toolTip = toolTip
        self.translatesAutoresizingMaskIntoConstraints = false
    }

    func reload<Value>(
        options: [SettingsPopupOption<Value>],
        selected selectedValue: Value
    ) where Value: RawRepresentable, Value.RawValue == String {
        removeAllItems()

        for option in options {
            addItem(withTitle: option.title)
            lastItem?.representedObject = option.value.rawValue
        }

        selectRepresentedString(selectedValue.rawValue)
    }

    func reloadInputSources(_ inputSources: [InputSourceDescriptor], selectedID: String?) {
        removeAllItems()
        addItem(withTitle: "不切换")
        lastItem?.representedObject = ""

        for source in inputSources {
            addItem(withTitle: source.name)
            lastItem?.representedObject = source.id
        }

        selectRepresentedString(selectedID ?? "")
    }

    func selectedValue<Value>(_ valueType: Value.Type) -> Value? where Value: RawRepresentable, Value.RawValue == String {
        guard let rawValue = selectedItem?.representedObject as? String else {
            return nil
        }
        return Value(rawValue: rawValue)
    }

    var selectedRepresentedString: String? {
        selectedItem?.representedObject as? String
    }

    private func selectRepresentedString(_ rawValue: String) {
        if let index = itemArray.firstIndex(where: { $0.representedObject as? String == rawValue }) {
            selectItem(at: index)
        } else {
            selectItem(at: 0)
        }
    }
}
