import Foundation
import AutoInputCore

func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String) {
    if actual != expected {
        fatalError("\(message): expected \(expected), got \(actual)")
    }
}

func expectNil<T>(_ actual: T?, _ message: String) {
    if actual != nil {
        fatalError("\(message): expected nil, got \(String(describing: actual))")
    }
}

func expectNotNil<T>(_ actual: T?, _ message: String) -> T {
    guard let actual else {
        fatalError("\(message): expected non-nil")
    }
    return actual
}

func testExactBundleRuleWinsOverDefaultInputSource() {
    let config = AutoInputConfig(
        defaultInputSourceID: "com.apple.keylayout.US",
        defaultInputSourceName: "ABC",
        isEnabled: true,
        hasOpenedSettings: false,
        rules: [
            AppInputRule(
                bundleID: "com.microsoft.VSCode",
                appName: "Code",
                inputSourceID: "com.apple.inputmethod.SCIM.ITABC",
                inputSourceName: "简体拼音",
                forceEnglishPunctuation: false
            )
        ]
    )

    let target = config.targetInputSourceID(for: "com.microsoft.VSCode")

    expectEqual(target, "com.apple.inputmethod.SCIM.ITABC", "exact rule should win")
}

func testTargetInputSourceIncludesEnglishPunctuationPreference() {
    let config = AutoInputConfig(
        defaultInputSourceID: "com.apple.keylayout.US",
        defaultInputSourceName: "ABC",
        isEnabled: true,
        hasOpenedSettings: false,
        rules: [
            AppInputRule(
                bundleID: "com.apple.Terminal",
                appName: "Terminal",
                inputSourceID: "com.apple.inputmethod.SCIM.ITABC",
                inputSourceName: "简体拼音",
                forceEnglishPunctuation: true
            )
        ]
    )

    let target = expectNotNil(
        config.targetInputSource(for: "com.apple.Terminal"),
        "exact rule should produce a target input source"
    )

    expectEqual(target.id, "com.apple.inputmethod.SCIM.ITABC", "target should use the rule input source")
    expectEqual(target.forceEnglishPunctuation, true, "target should carry punctuation preference")
}

func testDefaultTargetDoesNotForceEnglishPunctuation() {
    let config = AutoInputConfig(
        defaultInputSourceID: "com.apple.keylayout.US",
        defaultInputSourceName: "ABC",
        isEnabled: true,
        hasOpenedSettings: false,
        rules: []
    )

    let target = expectNotNil(
        config.targetInputSource(for: "com.example.Unknown"),
        "default should produce a target input source"
    )

    expectEqual(target.id, "com.apple.keylayout.US", "target should use the default input source")
    expectEqual(target.forceEnglishPunctuation, false, "default target should not invent punctuation preference")
}

func testDefaultInputSourceIsUsedWhenNoRuleMatches() {
    let config = AutoInputConfig(
        defaultInputSourceID: "com.apple.keylayout.US",
        defaultInputSourceName: "ABC",
        isEnabled: true,
        hasOpenedSettings: false,
        rules: []
    )

    let target = config.targetInputSourceID(for: "com.apple.Terminal")

    expectEqual(target, "com.apple.keylayout.US", "default source should be used")
}

func testDisabledConfigDoesNotReturnATarget() {
    let config = AutoInputConfig(
        defaultInputSourceID: "com.apple.keylayout.US",
        defaultInputSourceName: "ABC",
        isEnabled: false,
        hasOpenedSettings: true,
        rules: [
            AppInputRule(
                bundleID: "com.apple.Terminal",
                appName: "Terminal",
                inputSourceID: "com.apple.keylayout.US",
                inputSourceName: "ABC",
                forceEnglishPunctuation: true
            )
        ]
    )

    let target = config.targetInputSourceID(for: "com.apple.Terminal")

    expectNil(target, "disabled config should not switch")
}

func testConfigStoreRoundTripsJSON() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let store = ConfigStore(configDirectory: directory)
    let config = AutoInputConfig(
        defaultInputSourceID: "com.apple.keylayout.US",
        defaultInputSourceName: "ABC",
        isEnabled: true,
        hasOpenedSettings: true,
        rules: [
            AppInputRule(
                bundleID: "com.googlecode.iterm2",
                appName: "iTerm2",
                inputSourceID: "com.apple.keylayout.US",
                inputSourceName: "ABC",
                forceEnglishPunctuation: true
            )
        ]
    )

    try store.save(config)
    let loaded = try store.load()

    expectEqual(loaded, config, "config should round trip through JSON")
}

func testConfigStoreLoadsEmptyConfigWhenFileIsMissing() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let store = ConfigStore(configDirectory: directory)

    let loaded = try store.load()

    expectEqual(loaded, .empty, "missing config should load empty defaults")
}

func testInvalidConfigCanBeBackedUpBeforeDefaultsAreSaved() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let store = ConfigStore(configDirectory: directory)
    let invalidData = Data("{ broken json".utf8)

    try FileManager.default.createDirectory(
        at: directory,
        withIntermediateDirectories: true
    )
    try invalidData.write(to: store.configURL)

    let backupURL = try store.backupInvalidConfig(suffix: "20260430T120000Z")

    expectEqual(
        backupURL.lastPathComponent,
        "config.invalid.20260430T120000Z.json",
        "backup should use a recognizable invalid-config name"
    )
    expectEqual(
        FileManager.default.fileExists(atPath: store.configURL.path),
        false,
        "invalid config should be moved away before defaults are saved"
    )
    expectEqual(
        try Data(contentsOf: backupURL),
        invalidData,
        "backup should preserve the original invalid config contents"
    )
}

func testLegacyConfigDefaultsToSystemAppearance() throws {
    let json = """
    {
      "schemaVersion": 1,
      "defaultInputSourceID": null,
      "defaultInputSourceName": null,
      "isEnabled": true,
      "hasOpenedSettings": true,
      "rules": []
    }
    """

    let data = Data(json.utf8)
    let config = try JSONDecoder().decode(AutoInputConfig.self, from: data)

    expectEqual(config.appearanceMode, .system, "missing appearance mode should default to system")
}

func testConfigStoreRoundTripsAppearanceMode() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let store = ConfigStore(configDirectory: directory)
    let config = AutoInputConfig(
        defaultInputSourceID: nil,
        defaultInputSourceName: nil,
        isEnabled: true,
        hasOpenedSettings: true,
        appearanceMode: .light,
        rules: []
    )

    try store.save(config)
    let loaded = try store.load()

    expectEqual(loaded.appearanceMode, .light, "appearance mode should round trip through JSON")
    expectEqual(loaded, config, "config should round trip with appearance mode")
}

func testLegacyConfigDefaultsNewPreferences() throws {
    let json = """
    {
      "schemaVersion": 1,
      "defaultInputSourceID": null,
      "defaultInputSourceName": null,
      "isEnabled": true,
      "hasOpenedSettings": true,
      "appearanceMode": "system",
      "rules": []
    }
    """

    let data = Data(json.utf8)
    let config = try JSONDecoder().decode(AutoInputConfig.self, from: data)

    expectEqual(config.launchAtLogin, false, "missing launch at login should default off")
    expectEqual(config.accentColor, .system, "missing accent color should default to system")
    expectEqual(config.interfaceDensity, .comfortable, "missing density should default comfortable")
    expectEqual(config.statusBarIcon, .keyboard, "missing status icon should default keyboard")
}

func testConfigStoreRoundTripsNewPreferences() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let store = ConfigStore(configDirectory: directory)
    let config = AutoInputConfig(
        defaultInputSourceID: nil,
        defaultInputSourceName: nil,
        isEnabled: true,
        hasOpenedSettings: true,
        appearanceMode: .dark,
        launchAtLogin: true,
        accentColor: .blue,
        interfaceDensity: .compact,
        statusBarIcon: .sparkles,
        rules: []
    )

    try store.save(config)
    let loaded = try store.load()

    expectEqual(loaded, config, "new preferences should round trip through JSON")
}

func testUpsertingRuleReplacesExistingBundleRule() {
    var config = AutoInputConfig(
        defaultInputSourceID: nil,
        defaultInputSourceName: nil,
        isEnabled: true,
        hasOpenedSettings: true,
        rules: [
            AppInputRule(
                bundleID: "com.apple.Terminal",
                appName: "Terminal",
                inputSourceID: "old",
                inputSourceName: "Old",
                forceEnglishPunctuation: false
            )
        ]
    )

    config.upsertRule(AppInputRule(
        bundleID: "com.apple.Terminal",
        appName: "Terminal",
        inputSourceID: "new",
        inputSourceName: "New",
        forceEnglishPunctuation: true
    ))

    expectEqual(config.rules.count, 1, "upsert should not duplicate bundle rules")
    expectEqual(config.rules[0].inputSourceID, "new", "upsert should replace input source")
    expectEqual(config.rules[0].forceEnglishPunctuation, true, "upsert should replace punctuation flag")
}

func testUpdatingRuleInputSourceUsesDescriptor() {
    var config = AutoInputConfig(
        defaultInputSourceID: nil,
        defaultInputSourceName: nil,
        isEnabled: true,
        hasOpenedSettings: true,
        rules: [
            AppInputRule(
                bundleID: "com.apple.Terminal",
                appName: "Terminal",
                inputSourceID: "old",
                inputSourceName: "Old",
                forceEnglishPunctuation: false
            )
        ]
    )

    let updated = config.updateRule(
        bundleID: "com.apple.Terminal",
        selection: .fixed(InputSourceDescriptor(id: "new", name: "New", isASCII: true))
    )

    expectEqual(updated, true, "existing rule should be updated")
    expectEqual(config.rules[0].inputSourceID, "new", "input source id should come from descriptor")
    expectEqual(config.rules[0].inputSourceName, "New", "input source name should come from descriptor")
}

func testUpdatingMissingRuleReturnsFalse() {
    var config = AutoInputConfig.empty

    let updatedSource = config.updateRule(
        bundleID: "com.example.Missing",
        selection: .fixed(InputSourceDescriptor(id: "abc", name: "ABC", isASCII: true))
    )
    let updatedPunctuation = config.updateRule(
        bundleID: "com.example.Missing",
        forceEnglishPunctuation: true
    )

    expectEqual(updatedSource, false, "missing source update should report failure")
    expectEqual(updatedPunctuation, false, "missing punctuation update should report failure")
}

func testRemovingRuleByBundleID() {
    var config = AutoInputConfig(
        defaultInputSourceID: nil,
        defaultInputSourceName: nil,
        isEnabled: true,
        hasOpenedSettings: true,
        rules: [
            AppInputRule(
                bundleID: "com.apple.Terminal",
                appName: "Terminal",
                inputSourceID: "terminal",
                inputSourceName: "Terminal Source",
                forceEnglishPunctuation: false
            ),
            AppInputRule(
                bundleID: "com.microsoft.VSCode",
                appName: "Code",
                inputSourceID: "code",
                inputSourceName: "Code Source",
                forceEnglishPunctuation: true
            )
        ]
    )

    config.removeRule(bundleID: "com.apple.Terminal")

    expectEqual(config.rules.map(\.bundleID), ["com.microsoft.VSCode"], "only matching rule should be removed")
}

func testDefaultInputSourceCanBeSetAndCleared() {
    var config = AutoInputConfig.empty

    config.setDefaultInputSource(InputSourceDescriptor(id: "abc", name: "ABC", isASCII: true))

    expectEqual(config.defaultInputSourceID, "abc", "default source id should be stored")
    expectEqual(config.defaultInputSourceName, "ABC", "default source name should be stored")

    config.setDefaultInputSource(nil)

    expectNil(config.defaultInputSourceID, "clearing default source should remove id")
    expectNil(config.defaultInputSourceName, "clearing default source should remove name")
}

func testTargetInputSourceReturnsNilWithoutRuleOrDefault() {
    let config = AutoInputConfig.empty

    let target = config.targetInputSource(for: "com.example.Unknown")

    expectNil(target, "missing default and rule should not switch input source")
}

func testRuleSearchMatchesNameBundleIDAndEmptyQuery() {
    let rule = AppInputRule(
        bundleID: "com.microsoft.VSCode",
        appName: "Code",
        inputSourceID: "abc",
        inputSourceName: "ABC",
        forceEnglishPunctuation: true
    )

    expectEqual(rule.matchesSearch("code"), true, "search should match app name case-insensitively")
    expectEqual(rule.matchesSearch("microsoft"), true, "search should match bundle id")
    expectEqual(rule.matchesSearch("  "), true, "empty search should match every rule")
    expectEqual(rule.matchesSearch("terminal"), false, "unrelated search should not match")
}

func testRunningApplicationCandidatesFilterSelfAndMissingBundleIDs() {
    let candidates = RunningApplicationCandidate.candidates(
        from: [
            RunningApplicationCandidate.RawApplication(
                bundleID: "com.apple.Terminal",
                localizedName: "Terminal",
                bundleName: nil,
                bundlePath: "/System/Applications/Utilities/Terminal.app",
                isRegularApplication: true
            ),
            RunningApplicationCandidate.RawApplication(
                bundleID: "",
                localizedName: "No Bundle",
                bundleName: nil
            ),
            RunningApplicationCandidate.RawApplication(
                bundleID: nil,
                localizedName: "Nil Bundle",
                bundleName: nil
            ),
            RunningApplicationCandidate.RawApplication(
                bundleID: "com.example.AutoInput",
                localizedName: "AutoInput",
                bundleName: nil
            )
        ],
        excludingBundleID: "com.example.AutoInput"
    )

    expectEqual(candidates.count, 1, "only configurable external apps should remain")
    expectEqual(candidates[0].bundleID, "com.apple.Terminal", "terminal should remain")
}

func testRunningApplicationCandidatesOnlyIncludeTopLevelRegularApps() {
    let candidates = RunningApplicationCandidate.candidates(
        from: [
            RunningApplicationCandidate.RawApplication(
                bundleID: "com.googlecode.iterm2",
                localizedName: "iTerm2",
                bundleName: nil,
                bundlePath: "/Applications/iTerm.app",
                isRegularApplication: true
            ),
            RunningApplicationCandidate.RawApplication(
                bundleID: "com.raycast.macos.Renderer",
                localizedName: "Raycast Web Content",
                bundleName: nil,
                bundlePath: "/Applications/Raycast.app/Contents/Frameworks/Raycast Helper (Renderer).app",
                isRegularApplication: true
            ),
            RunningApplicationCandidate.RawApplication(
                bundleID: "com.apple.LocalAuthenticationRemoteService",
                localizedName: "LocalAuthenticationRemoteService",
                bundleName: nil,
                bundlePath: "/System/Library/CoreServices/LocalAuthenticationRemoteService.app",
                isRegularApplication: false
            ),
            RunningApplicationCandidate.RawApplication(
                bundleID: "com.example.NoBundlePath",
                localizedName: "No Bundle Path",
                bundleName: nil,
                bundlePath: nil,
                isRegularApplication: true
            )
        ],
        excludingBundleID: nil
    )

    expectEqual(candidates.map(\.bundleID), ["com.googlecode.iterm2"], "only top-level regular apps should remain")
}

func testRunningApplicationCandidatesCollapseDuplicatesAndUseBestName() {
    let candidates = RunningApplicationCandidate.candidates(
        from: [
            RunningApplicationCandidate.RawApplication(
                bundleID: "com.example.Editor",
                localizedName: nil,
                bundleName: "Editor",
                bundlePath: "/Applications/Editor.app",
                isRegularApplication: true
            ),
            RunningApplicationCandidate.RawApplication(
                bundleID: "com.example.Editor",
                localizedName: "Editor Pro",
                bundleName: "Editor",
                bundlePath: "/Applications/Editor.app",
                isRegularApplication: true
            )
        ],
        excludingBundleID: nil
    )

    expectEqual(candidates.count, 1, "duplicate bundle ids should collapse")
    expectEqual(candidates[0].appName, "Editor Pro", "localized names should replace weaker names")
}

func testRunningApplicationCandidatesSortByNameThenBundleID() {
    let candidates = RunningApplicationCandidate.candidates(
        from: [
            RunningApplicationCandidate.RawApplication(
                bundleID: "com.example.ZedB",
                localizedName: "Zed",
                bundleName: nil,
                bundlePath: "/Applications/ZedB.app",
                isRegularApplication: true
            ),
            RunningApplicationCandidate.RawApplication(
                bundleID: "com.example.Alpha",
                localizedName: "Alpha",
                bundleName: nil,
                bundlePath: "/Applications/Alpha.app",
                isRegularApplication: true
            ),
            RunningApplicationCandidate.RawApplication(
                bundleID: "com.example.ZedA",
                localizedName: "Zed",
                bundleName: nil,
                bundlePath: "/Applications/ZedA.app",
                isRegularApplication: true
            )
        ],
        excludingBundleID: nil
    )

    expectEqual(candidates.map(\.bundleID), [
        "com.example.Alpha",
        "com.example.ZedA",
        "com.example.ZedB"
    ], "candidates should sort by display name then bundle id")
}

func testKeepCurrentRuleSkipsDefaultAndSurvivesReload() throws {
    let legacyRule = Data("""
        {"bundleID":"com.example.Remote","appName":"远程桌面","inputSourceID":"abc",
         "inputSourceName":"ABC","forceEnglishPunctuation":true}
        """.utf8)
    let rule = try JSONDecoder().decode(AppInputRule.self, from: legacyRule)
    let bundleID = rule.bundleID
    var config = AutoInputConfig(
        defaultInputSourceID: "pinyin",
        defaultInputSourceName: "简体拼音",
        isEnabled: true,
        hasOpenedSettings: false,
        rules: [rule]
    )

    expectEqual(config.targetInputSource(for: bundleID), TargetInputSource(id: "abc", forceEnglishPunctuation: true),
                "legacy rule still selects its input source and punctuation")
    expectEqual(config.updateRule(bundleID: bundleID, selection: .keepCurrent), true, "keep-current mode should be editable")
    expectNil(config.targetInputSource(for: bundleID), "keep-current rule skips the default and applies no punctuation")
    expectEqual(config.targetInputSourceID(for: "com.example.Other"), "pinyin", "unmatched apps still get the default")

    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = ConfigStore(configDirectory: directory)
    try store.save(config)
    var reloaded = try store.load()
    expectEqual(reloaded, config, "keep-current preference should round-trip")
    expectNil(reloaded.targetInputSource(for: bundleID), "reloaded rule should skip the default")

    let fixedSource = InputSourceDescriptor(id: "abc", name: "ABC", isASCII: true)
    expectEqual(reloaded.updateRule(bundleID: bundleID, selection: .fixed(fixedSource)), true,
                "the rule can return to fixed input")
    expectEqual(reloaded.targetInputSource(for: bundleID), TargetInputSource(id: "abc", forceEnglishPunctuation: true),
                "fixed input should restore the previous punctuation preference")
    reloaded.removeRule(bundleID: bundleID)
    expectEqual(reloaded.targetInputSourceID(for: bundleID), "pinyin", "deleting the rule restores the default")

    config.setDefaultInputSource(nil)
    expectNil(config.targetInputSource(for: bundleID), "keep-current mode works without a default")
}
