import Foundation

public struct ApplicationRuleArchive: Codable, Equatable {
    public struct DefaultSource: Codable, Equatable {
        public let id: String
        public let name: String
    }

    public enum ArchiveError: LocalizedError {
        case unsupportedVersion(Int)
        case invalidRules
        case fileTooLarge

        public var errorDescription: String? {
            switch self {
            case .unsupportedVersion(let version):
                return "不支持规则文件版本 \(version)。"
            case .invalidRules:
                return "规则文件包含重复的应用或缺少必要的输入法信息。"
            case .fileTooLarge:
                return "规则文件超过 1 MB。"
            }
        }
    }

    public static let maximumBytes = 1_048_576
    public let version: Int
    public let rules: [AppInputRule]
    public let defaultInputSource: DefaultSource?

    public init(config: AutoInputConfig) {
        version = 1
        rules = config.rules
        defaultInputSource = config.defaultInputSourceID.map {
            DefaultSource(id: $0, name: config.defaultInputSourceName ?? $0)
        }
    }

    public static func read(_ data: Data) throws -> Self {
        struct Version: Decodable { let version: Int }
        guard data.count <= maximumBytes else { throw ArchiveError.fileTooLarge }
        let decoder = JSONDecoder()
        let version = try decoder.decode(Version.self, from: data).version
        guard version == 1 else { throw ArchiveError.unsupportedVersion(version) }
        let archive = try decoder.decode(Self.self, from: data)
        guard Set(archive.rules.map(\.bundleID)).count == archive.rules.count,
              archive.rules.allSatisfy({
                  !$0.bundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                      && !$0.appName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                      && ($0.mode != .fixed || !$0.inputSourceID.isEmpty)
              }),
              archive.defaultInputSource?.id.isEmpty != true else { throw ArchiveError.invalidRules }
        return archive
    }
}

public struct ApplicationRuleImportPlan {
    public enum Item: Equatable {
        case application(AppInputRule)
        case defaultSource(ApplicationRuleArchive.DefaultSource)

        public var title: String {
            switch self {
            case .application(let rule): rule.appName
            case .defaultSource: "默认输入法"
            }
        }

        public var requiredSourceID: String? {
            switch self {
            case .application(let rule): rule.mode == .fixed ? rule.inputSourceID : nil
            case .defaultSource(let source): source.id
            }
        }

        public var description: String {
            switch self {
            case .application(let rule):
                switch rule.mode {
                case .fixed: rule.inputSourceName + (rule.forceEnglishPunctuation ? " · 英文标点" : "")
                case .keepCurrent: "保持当前输入法"
                case .rememberLast: "记住上次使用"
                }
            case .defaultSource(let source): source.name
            }
        }
    }

    public struct Entry {
        public let item: Item
        public let existingItem: Item?
        public let missingSource: Bool

        public var hasConflict: Bool { existingItem != nil }
    }

    public struct Choice {
        public let replaceExisting: Bool
        public let replacementSourceID: String?

        public init(replaceExisting: Bool = false, replacementSourceID: String? = nil) {
            self.replaceExisting = replaceExisting
            self.replacementSourceID = replacementSourceID
        }
    }

    public let entries: [Entry]
    private let archive: ApplicationRuleArchive
    private let localSnapshot: ApplicationRuleArchive

    public init(archive: ApplicationRuleArchive, local: AutoInputConfig, sources: [InputSourceDescriptor]) {
        self.archive = archive
        self.localSnapshot = ApplicationRuleArchive(config: local)
        let available = Set(sources.map(\.id))
        var entries: [Entry] = []
        var localRules: [String: AppInputRule] = [:]
        for rule in local.rules where localRules[rule.bundleID] == nil { localRules[rule.bundleID] = rule }
        for rule in archive.rules {
            let existing = localRules[rule.bundleID]
            guard existing != rule else { continue }
            let item = Item.application(rule)
            entries.append(Entry(item: item, existingItem: existing.map(Item.application),
                                 missingSource: item.requiredSourceID.map { !available.contains($0) } ?? false))
        }
        if let source = archive.defaultInputSource, local.defaultInputSourceID != source.id {
            let existing = local.defaultInputSourceID.map {
                Item.defaultSource(.init(id: $0, name: local.defaultInputSourceName ?? $0))
            }
            entries.append(Entry(item: .defaultSource(source), existingItem: existing,
                                 missingSource: !available.contains(source.id)))
        }
        self.entries = entries
    }

    public func merge(
        into local: AutoInputConfig, sources: [InputSourceDescriptor], choices: [Choice]
    ) -> AutoInputConfig? {
        let freshPlan = Self(archive: archive, local: local, sources: sources)
        guard ApplicationRuleArchive(config: local) == localSnapshot,
              entries.count == choices.count, entries.elementsEqual(freshPlan.entries, by: {
            $0.item == $1.item && $0.hasConflict == $1.hasConflict && $0.missingSource == $1.missingSource
        }) else { return nil }
        var result = local
        for (entry, choice) in zip(entries, choices) {
            guard !entry.hasConflict || choice.replaceExisting else { continue }
            let replacement = choice.replacementSourceID.flatMap { id in sources.first { $0.id == id } }
            if entry.missingSource, choice.replacementSourceID != nil, replacement == nil { return nil }
            guard !entry.missingSource || replacement != nil else { continue }

            switch entry.item {
            case .application(var rule):
                if entry.missingSource, let replacement {
                    rule.inputSourceID = replacement.id
                    rule.inputSourceName = replacement.name
                }
                result.upsertRule(rule)
            case .defaultSource(let source):
                result.defaultInputSourceID = entry.missingSource ? replacement?.id : source.id
                result.defaultInputSourceName = entry.missingSource ? replacement?.name : source.name
            }
        }
        return result
    }
}
