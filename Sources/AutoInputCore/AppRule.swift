import Foundation

public enum AppInputRuleMode: String, Codable {
    case fixed
    case keepCurrent
    case rememberLast
}

public enum AppInputRuleSelection {
    case fixed(InputSourceDescriptor)
    case keepCurrent
    case rememberLast
}

public struct AppInputRule: Codable, Equatable, Identifiable {
    public var id: String { bundleID }
    public var bundleID: String
    public var appName: String
    public var inputSourceID: String
    public var inputSourceName: String
    public var forceEnglishPunctuation: Bool
    public var mode: AppInputRuleMode

    public init(
        bundleID: String,
        appName: String,
        inputSourceID: String,
        inputSourceName: String,
        forceEnglishPunctuation: Bool,
        mode: AppInputRuleMode = .fixed
    ) {
        self.bundleID = bundleID
        self.appName = appName
        self.inputSourceID = inputSourceID
        self.inputSourceName = inputSourceName
        self.forceEnglishPunctuation = forceEnglishPunctuation
        self.mode = mode
    }

    private enum CodingKeys: String, CodingKey {
        case bundleID, appName, inputSourceID, inputSourceName
        case forceEnglishPunctuation, mode, keepsCurrentInputSource
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        bundleID = try values.decode(String.self, forKey: .bundleID)
        appName = try values.decode(String.self, forKey: .appName)
        inputSourceID = try values.decode(String.self, forKey: .inputSourceID)
        inputSourceName = try values.decode(String.self, forKey: .inputSourceName)
        forceEnglishPunctuation = try values.decode(Bool.self, forKey: .forceEnglishPunctuation)
        if let savedMode = try values.decodeIfPresent(AppInputRuleMode.self, forKey: .mode) {
            mode = savedMode
        } else {
            let keepsCurrent = try values.decodeIfPresent(Bool.self, forKey: .keepsCurrentInputSource) ?? false
            mode = keepsCurrent ? .keepCurrent : .fixed
        }
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(bundleID, forKey: .bundleID)
        try values.encode(appName, forKey: .appName)
        try values.encode(inputSourceID, forKey: .inputSourceID)
        try values.encode(inputSourceName, forKey: .inputSourceName)
        try values.encode(forceEnglishPunctuation, forKey: .forceEnglishPunctuation)
        try values.encode(mode, forKey: .mode)
        try values.encode(mode == .keepCurrent, forKey: .keepsCurrentInputSource)
    }

    public func matchesSearch(_ query: String) -> Bool {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return true }
        return appName.localizedCaseInsensitiveContains(normalized)
            || bundleID.localizedCaseInsensitiveContains(normalized)
    }
}

public enum AppAppearanceMode: String, Codable, CaseIterable {
    case system
    case light
    case dark
}

public enum AppAccentColor: String, Codable, CaseIterable {
    case system
    case blue
    case green
    case orange
    case pink
}

public enum AppInterfaceDensity: String, Codable, CaseIterable {
    case comfortable
    case compact
}

public enum AppStatusBarIcon: String, Codable, CaseIterable {
    case keyboard
    case sparkles
    case text
}

public struct AutoInputConfig: Codable, Equatable {
    public var schemaVersion: Int
    public var defaultInputSourceID: String?
    public var defaultInputSourceName: String?
    public var isEnabled: Bool
    public var hasOpenedSettings: Bool
    public var appearanceMode: AppAppearanceMode
    public var launchAtLogin: Bool
    public var accentColor: AppAccentColor
    public var interfaceDensity: AppInterfaceDensity
    public var statusBarIcon: AppStatusBarIcon
    public var rules: [AppInputRule]
    public var chromeWebsiteRulesEnabled: Bool
    public var chromeWebsiteRules: [WebsiteInputRule]

    public init(
        schemaVersion: Int = 1,
        defaultInputSourceID: String?,
        defaultInputSourceName: String?,
        isEnabled: Bool,
        hasOpenedSettings: Bool,
        appearanceMode: AppAppearanceMode = .system,
        launchAtLogin: Bool = false,
        accentColor: AppAccentColor = .system,
        interfaceDensity: AppInterfaceDensity = .comfortable,
        statusBarIcon: AppStatusBarIcon = .keyboard,
        rules: [AppInputRule],
        chromeWebsiteRulesEnabled: Bool = false,
        chromeWebsiteRules: [WebsiteInputRule] = []
    ) {
        self.schemaVersion = schemaVersion
        self.defaultInputSourceID = defaultInputSourceID
        self.defaultInputSourceName = defaultInputSourceName
        self.isEnabled = isEnabled
        self.hasOpenedSettings = hasOpenedSettings
        self.appearanceMode = appearanceMode
        self.launchAtLogin = launchAtLogin
        self.accentColor = accentColor
        self.interfaceDensity = interfaceDensity
        self.statusBarIcon = statusBarIcon
        self.rules = rules
        self.chromeWebsiteRulesEnabled = chromeWebsiteRulesEnabled
        self.chromeWebsiteRules = chromeWebsiteRules
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case defaultInputSourceID
        case defaultInputSourceName
        case isEnabled
        case hasOpenedSettings
        case appearanceMode
        case launchAtLogin
        case accentColor
        case interfaceDensity
        case statusBarIcon
        case rules
        case chromeWebsiteRulesEnabled
        case chromeWebsiteRules
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        defaultInputSourceID = try container.decodeIfPresent(String.self, forKey: .defaultInputSourceID)
        defaultInputSourceName = try container.decodeIfPresent(String.self, forKey: .defaultInputSourceName)
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        hasOpenedSettings = try container.decodeIfPresent(Bool.self, forKey: .hasOpenedSettings) ?? false
        appearanceMode = try container.decodeIfPresent(AppAppearanceMode.self, forKey: .appearanceMode) ?? .system
        launchAtLogin = try container.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        accentColor = try container.decodeIfPresent(AppAccentColor.self, forKey: .accentColor) ?? .system
        interfaceDensity = try container.decodeIfPresent(AppInterfaceDensity.self, forKey: .interfaceDensity) ?? .comfortable
        statusBarIcon = try container.decodeIfPresent(AppStatusBarIcon.self, forKey: .statusBarIcon) ?? .keyboard
        rules = try container.decodeIfPresent([AppInputRule].self, forKey: .rules) ?? []
        chromeWebsiteRulesEnabled = try container.decodeIfPresent(Bool.self, forKey: .chromeWebsiteRulesEnabled) ?? false
        chromeWebsiteRules = try container.decodeIfPresent([WebsiteInputRule].self, forKey: .chromeWebsiteRules) ?? []
    }

    public static var empty: AutoInputConfig {
        AutoInputConfig(
            defaultInputSourceID: nil,
            defaultInputSourceName: nil,
            isEnabled: true,
            hasOpenedSettings: false,
            rules: []
        )
    }

    public func targetInputSourceID(for bundleID: String?) -> String? {
        targetInputSource(for: bundleID)?.id
    }

    public func targetInputSource(
        for bundleID: String?,
        rememberedInputSourceID: String? = nil
    ) -> TargetInputSource? {
        guard isEnabled else { return nil }

        if let bundleID, let rule = rules.first(where: { $0.bundleID == bundleID }) {
            switch rule.mode {
            case .keepCurrent:
                return nil
            case .rememberLast:
                if let rememberedInputSourceID {
                    return TargetInputSource(id: rememberedInputSourceID, forceEnglishPunctuation: false)
                }
            case .fixed:
                return TargetInputSource(id: rule.inputSourceID, forceEnglishPunctuation: rule.forceEnglishPunctuation)
            }
        }

        return defaultInputSourceID.map {
            TargetInputSource(id: $0, forceEnglishPunctuation: false)
        }
    }

    public mutating func upsertRule(_ rule: AppInputRule) {
        if let index = rules.firstIndex(where: { $0.bundleID == rule.bundleID }) {
            rules[index] = rule
        } else {
            rules.append(rule)
        }
    }

    @discardableResult
    public mutating func updateRule(bundleID: String, selection: AppInputRuleSelection) -> Bool {
        guard let index = rules.firstIndex(where: { $0.bundleID == bundleID }) else {
            return false
        }

        switch selection {
        case .fixed(let source):
            rules[index].mode = .fixed
            rules[index].inputSourceID = source.id
            rules[index].inputSourceName = source.name
        case .keepCurrent:
            rules[index].mode = .keepCurrent
        case .rememberLast:
            rules[index].mode = .rememberLast
        }
        return true
    }

    @discardableResult
    public mutating func updateRule(bundleID: String, forceEnglishPunctuation: Bool) -> Bool {
        guard let index = rules.firstIndex(where: { $0.bundleID == bundleID }) else {
            return false
        }

        rules[index].forceEnglishPunctuation = forceEnglishPunctuation
        return true
    }

    public mutating func removeRule(bundleID: String) {
        rules.removeAll { $0.bundleID == bundleID }
    }

    public mutating func setDefaultInputSource(_ source: InputSourceDescriptor?) {
        defaultInputSourceID = source?.id
        defaultInputSourceName = source?.name
    }
}

public struct TargetInputSource: Equatable {
    public var id: String
    public var forceEnglishPunctuation: Bool

    public init(id: String, forceEnglishPunctuation: Bool) {
        self.id = id
        self.forceEnglishPunctuation = forceEnglishPunctuation
    }
}

public struct InputSourceDescriptor: Codable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var isASCII: Bool

    public init(id: String, name: String, isASCII: Bool) {
        self.id = id
        self.name = name
        self.isASCII = isASCII
    }
}

public struct RunningApplicationCandidate: Equatable, Identifiable {
    public struct RawApplication: Equatable {
        public var bundleID: String?
        public var localizedName: String?
        public var bundleName: String?
        public var bundlePath: String?
        public var isRegularApplication: Bool

        public init(
            bundleID: String?,
            localizedName: String?,
            bundleName: String?,
            bundlePath: String? = nil,
            isRegularApplication: Bool = true
        ) {
            self.bundleID = bundleID
            self.localizedName = localizedName
            self.bundleName = bundleName
            self.bundlePath = bundlePath
            self.isRegularApplication = isRegularApplication
        }
    }

    public var id: String { bundleID }
    public var bundleID: String
    public var appName: String

    public init(bundleID: String, appName: String) {
        self.bundleID = bundleID
        self.appName = appName
    }

    public static func candidates(
        from applications: [RawApplication],
        excludingBundleID excludedBundleID: String?
    ) -> [RunningApplicationCandidate] {
        var byBundleID: [String: (candidate: RunningApplicationCandidate, namePriority: Int)] = [:]

        for application in applications {
            guard let bundleID = clean(application.bundleID),
                  bundleID != excludedBundleID,
                  isVisibleTopLevelApplication(application) else {
                continue
            }

            let name = bestName(for: application, bundleID: bundleID)
            let candidate = RunningApplicationCandidate(bundleID: bundleID, appName: name.value)

            if let existing = byBundleID[bundleID] {
                if name.priority > existing.namePriority {
                    byBundleID[bundleID] = (candidate, name.priority)
                }
            } else {
                byBundleID[bundleID] = (candidate, name.priority)
            }
        }

        return byBundleID.values
            .map(\.candidate)
            .sorted { left, right in
                let nameComparison = left.appName.localizedCaseInsensitiveCompare(right.appName)
                if nameComparison == .orderedSame {
                    return left.bundleID.localizedCaseInsensitiveCompare(right.bundleID) == .orderedAscending
                }
                return nameComparison == .orderedAscending
        }
    }

    private static func isVisibleTopLevelApplication(_ application: RawApplication) -> Bool {
        guard application.isRegularApplication,
              let bundlePath = clean(application.bundlePath),
              bundlePath.hasSuffix(".app"),
              !bundlePath.contains(".app/Contents/") else {
            return false
        }
        return true
    }

    private static func bestName(for application: RawApplication, bundleID: String) -> (value: String, priority: Int) {
        if let localizedName = clean(application.localizedName) {
            return (localizedName, 2)
        }
        if let bundleName = clean(application.bundleName) {
            return (bundleName, 1)
        }
        return (bundleID, 0)
    }

    private static func clean(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}
