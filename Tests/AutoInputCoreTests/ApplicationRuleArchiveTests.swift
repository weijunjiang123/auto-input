import Foundation
import AutoInputCore

func testApplicationRuleArchiveImport() throws {
    let pinyin = InputSourceDescriptor(id: "pinyin", name: "Pinyin", isASCII: false)
    let abc = InputSourceDescriptor(id: "abc", name: "ABC", isASCII: true)
    let conflict = AppInputRule(
        bundleID: "example.notes", appName: "Notes", inputSourceID: pinyin.id,
        inputSourceName: pinyin.name, forceEnglishPunctuation: true
    )
    let missing = AppInputRule(
        bundleID: "example.chat", appName: "Chat", inputSourceID: "missing",
        inputSourceName: "Missing", forceEnglishPunctuation: true
    )
    let keep = AppInputRule(
        bundleID: "example.keep", appName: "Remote", inputSourceID: "missing",
        inputSourceName: "Missing", forceEnglishPunctuation: false, mode: .keepCurrent
    )
    var from = AutoInputConfig.empty
    from.rules = [conflict, missing, keep]
    from.setDefaultInputSource(pinyin)
    from.appearanceMode = .dark
    from.launchAtLogin = true

    let data = try JSONEncoder().encode(ApplicationRuleArchive(config: from))
    let keys = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    expectEqual(Set(keys?.keys.map { $0 } ?? []), Set(["version", "rules", "defaultInputSource"]),
                "archive excludes device preferences")
    let archive = try ApplicationRuleArchive.read(data)
    expectEqual(archive.rules, from.rules, "rule modes and punctuation survive export")

    var local = AutoInputConfig.empty
    local.appearanceMode = .light
    local.chromeWebsiteRulesEnabled = true
    local.setDefaultInputSource(abc)
    var existing = conflict
    existing.inputSourceID = abc.id
    existing.inputSourceName = abc.name
    existing.forceEnglishPunctuation = false
    local.rules = [existing]
    let sources = [abc, pinyin]
    let plan = ApplicationRuleImportPlan(archive: archive, local: local, sources: sources)
    expectEqual(plan.entries.map(\.hasConflict), [true, false, false, true], "app and default conflicts are visible")
    expectEqual(plan.entries.map(\.missingSource), [false, true, false, false],
                "only modes requiring a source flag it as missing")

    let defaults = expectNotNil(plan.merge(into: local, sources: sources, choices: Array(
        repeating: .init(), count: plan.entries.count
    )), "default choices are valid")
    expectEqual(defaults.rules, [existing, keep], "default keeps conflicts and skips missing sources")
    expectEqual(defaults.defaultInputSourceID, abc.id, "default source does not get replaced without consent")

    let choices: [ApplicationRuleImportPlan.Choice] = [
        .init(replaceExisting: true), .init(replacementSourceID: abc.id), .init(), .init(replaceExisting: true)
    ]
    let merged = expectNotNil(plan.merge(into: local, sources: sources, choices: choices), "explicit choices are valid")
    expectEqual(merged.rules.map(\.inputSourceID), [pinyin.id, abc.id, "missing"], "applies replacement and override")
    expectEqual(merged.rules.map(\.forceEnglishPunctuation), [true, true, false], "import keeps punctuation preferences")
    expectEqual(merged.defaultInputSourceID, pinyin.id, "default changes only after explicit override")
    expectEqual(merged.appearanceMode, .light, "preserves local appearance")
    expectEqual(merged.launchAtLogin, false, "preserves local startup preference")
    expectEqual(merged.chromeWebsiteRulesEnabled, true, "preserves local website settings")

    var changed = local
    changed.rules[0].appName = "Changed during preview"
    expectNil(plan.merge(into: changed, sources: sources, choices: choices), "stale preview cannot apply")
    expectNil(plan.merge(into: local, sources: [abc], choices: choices), "removed input invalidates the preview")

    for invalid in [Data("not JSON".utf8), Data(#"{"version":999}"#.utf8), try JSONEncoder().encode(
        ApplicationRuleArchive(config: AutoInputConfig(
            defaultInputSourceID: nil, defaultInputSourceName: nil, isEnabled: true, hasOpenedSettings: true,
            rules: [conflict, conflict]
        ))
    )] {
        do {
            _ = try ApplicationRuleArchive.read(invalid)
            fatalError("invalid archives must be rejected")
        } catch { }
    }
}
