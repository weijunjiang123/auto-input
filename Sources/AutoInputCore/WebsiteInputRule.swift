import Foundation

public struct WebsiteInputRule: Codable, Equatable {
    public var domain: String
    public var inputSourceID: String
    public var inputSourceName: String

    public init?(domain: String, inputSourceID: String, inputSourceName: String) {
        guard let domain = Self.normalizedDomain(domain) else { return nil }
        self.domain = domain
        self.inputSourceID = inputSourceID
        self.inputSourceName = inputSourceName
    }

    public static func normalizedDomain(_ input: String) -> String? {
        var domain = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if domain.hasSuffix(".") { domain.removeLast() }
        guard !domain.isEmpty, domain.utf8.count <= 253 else { return nil }
        let labels = domain.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.allSatisfy({ label in
            (1...63).contains(label.utf8.count) && !label.hasPrefix("-") && !label.hasSuffix("-")
                && label.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 45 }
        }) else { return nil }
        return domain
    }
}

extension AutoInputConfig {
    public static let chromeBundleID = "com.google.Chrome"

    public func websiteTarget(for domain: String?, bundleID: String?) -> TargetInputSource? {
        guard isEnabled, chromeWebsiteRulesEnabled, bundleID == Self.chromeBundleID,
              let domain, let normalized = WebsiteInputRule.normalizedDomain(domain),
              let rule = chromeWebsiteRules.first(where: { $0.domain == normalized }) else { return nil }
        return TargetInputSource(id: rule.inputSourceID, forceEnglishPunctuation: false)
    }
}
