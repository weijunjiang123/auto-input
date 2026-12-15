import Foundation
import AutoInputCore

func testChromeWebsiteRules() throws {
    let rule = expectNotNil(
        WebsiteInputRule(domain: " GitHub.COM. ", inputSourceID: "abc", inputSourceName: "ABC"),
        "valid domain should normalize"
    )
    expectEqual(rule.domain, "github.com", "domain should normalize capitalization and trailing dot")
    for invalid in ["https://github.com", "github.com/path", "github.com:443", "*.github.com", "a..b", "-host"] {
        expectNil(WebsiteInputRule.normalizedDomain(invalid), "invalid domain should be rejected")
    }

    let oldJSON = Data(#"{"rules":[]}"#.utf8)
    var config = try JSONDecoder().decode(AutoInputConfig.self, from: oldJSON)
    expectEqual(config.chromeWebsiteRulesEnabled, false, "old configurations default to disabled")
    config.chromeWebsiteRules = [rule]
    config.setDefaultInputSource(InputSourceDescriptor(id: "pinyin", name: "Pinyin", isASCII: false))
    config.upsertRule(AppInputRule(
        bundleID: AutoInputConfig.chromeBundleID, appName: "Chrome", inputSourceID: "kana",
        inputSourceName: "Kana", forceEnglishPunctuation: true
    ))

    expectNil(config.websiteTarget(for: "github.com", bundleID: AutoInputConfig.chromeBundleID), "feature is opt-in")
    config.chromeWebsiteRulesEnabled = true
    expectEqual(
        config.websiteTarget(for: "GITHUB.COM", bundleID: AutoInputConfig.chromeBundleID),
        TargetInputSource(id: "abc", forceEnglishPunctuation: false),
        "a matching website rule provides the first-choice source"
    )
    for unmatched in [nil, "www.github.com", "github.com.example.org", "example.org"] {
        expectNil(config.websiteTarget(for: unmatched, bundleID: AutoInputConfig.chromeBundleID), "match is exact")
    }
    expectEqual(config.targetInputSourceID(for: AutoInputConfig.chromeBundleID), "kana", "Chrome application fallback")
    expectEqual(config.targetInputSourceID(for: "example.Other"), "pinyin", "global default fallback")
    expectNil(config.websiteTarget(for: "github.com", bundleID: "com.apple.Safari"), "only Chrome is supported")

    let decoded = try JSONDecoder().decode(AutoInputConfig.self, from: JSONEncoder().encode(config))
    expectEqual(decoded, config, "site rules survive a configuration round trip")
    config.isEnabled = false
    expectNil(config.websiteTarget(for: "github.com", bundleID: AutoInputConfig.chromeBundleID), "pause overrides site rules")
}
