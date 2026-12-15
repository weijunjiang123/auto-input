import Foundation
import AutoInputCore

func testApplicationInputSourceHistory() throws {
    let notes = "com.apple.Notes"
    let messages = "com.apple.MobileSMS"
    let notesRule = AppInputRule(
        bundleID: notes, appName: "Notes", inputSourceID: "abc", inputSourceName: "ABC",
        forceEnglishPunctuation: true, mode: .rememberLast
    )
    let messagesRule = AppInputRule(
        bundleID: messages, appName: "Messages", inputSourceID: "abc", inputSourceName: "ABC",
        forceEnglishPunctuation: false, mode: .rememberLast
    )
    var config = AutoInputConfig.empty
    config.rules = [notesRule, messagesRule]
    expectNil(config.targetInputSource(for: notes), "first activation without a default keeps current")

    config.setDefaultInputSource(InputSourceDescriptor(id: "abc", name: "ABC", isASCII: true))
    expectEqual(config.targetInputSource(for: notes), TargetInputSource(id: "abc", forceEnglishPunctuation: false),
                "first activation falls back to the default without applying punctuation")

    var history = ApplicationInputSourceHistory()
    history.activate(bundleID: notes, processID: 100)
    history.record("pinyin", frontmostProcessID: 100, config: config)
    history.record("abc", frontmostProcessID: 200, config: config)
    expectEqual(history.inputSourceID(for: notes), "pinyin", "a new foreground app cannot overwrite Notes")
    history.activate(bundleID: messages, processID: 200)
    history.record("abc", frontmostProcessID: 200, config: config)
    history.record("pinyin", frontmostProcessID: 100, config: config)
    expectEqual(history.inputSourceID(for: messages), "abc", "Messages keeps its independent history")
    expectEqual(
        config.targetInputSource(for: notes, rememberedInputSourceID: history.inputSourceID(for: notes)),
        TargetInputSource(id: "pinyin", forceEnglishPunctuation: false),
        "a remembered source takes precedence over the default"
    )

    config.isEnabled = false
    history.record("pinyin", frontmostProcessID: 200, config: config)
    expectEqual(history.inputSourceID(for: messages), "abc", "pausing does not update history")
    expectNil(config.targetInputSource(for: notes, rememberedInputSourceID: "pinyin"), "paused rules do not apply")
    config.isEnabled = true

    history.discardUnavailableSources(availableIDs: ["abc"])
    expectNil(history.inputSourceID(for: notes), "removing a source clears its history")
    expectEqual(config.targetInputSourceID(for: notes), "abc", "unavailable memory falls back to the default")
    config.removeRule(bundleID: messages)
    history.discardInactiveRules(in: config)
    config.upsertRule(messagesRule)
    expectNil(history.inputSourceID(for: messages), "recreating a removed rule starts without history")

    let encoded = try JSONEncoder().encode(config)
    let loaded = try JSONDecoder().decode(AutoInputConfig.self, from: encoded)
    expectEqual(loaded, config, "remember mode is persisted")
    expectNil(ApplicationInputSourceHistory().inputSourceID(for: notes), "a new session starts empty")

    let legacyKeepRule = Data("""
        {"bundleID":"com.example.Remote","appName":"Remote","inputSourceID":"abc",
         "inputSourceName":"ABC","forceEnglishPunctuation":false,"keepsCurrentInputSource":true}
        """.utf8)
    let decodedRule = try JSONDecoder().decode(AppInputRule.self, from: legacyKeepRule)
    expectEqual(decodedRule.mode, .keepCurrent, "keep-current rules from the previous format still work")
}
