/// Records input source IDs for the lifetime of the running app.
public struct ApplicationInputSourceHistory {
    private var activeApplication: (bundleID: String, processID: Int32)?
    private var sourceIDs: [String: String] = [:]

    public init() {}

    public mutating func activate(bundleID: String?, processID: Int32) {
        activeApplication = bundleID.map { ($0, processID) }
    }

    public func inputSourceID(for bundleID: String?) -> String? {
        bundleID.flatMap { sourceIDs[$0] }
    }

    public mutating func record(
        _ sourceID: String,
        frontmostProcessID: Int32?,
        config: AutoInputConfig
    ) {
        guard config.isEnabled,
              let activeApplication,
              activeApplication.processID == frontmostProcessID,
              config.rules.contains(where: {
                  $0.bundleID == activeApplication.bundleID && $0.mode == .rememberLast
              }) else { return }
        sourceIDs[activeApplication.bundleID] = sourceID
    }

    public mutating func discardInactiveRules(in config: AutoInputConfig) {
        let rememberedApps = Set(config.rules.filter { $0.mode == .rememberLast }.map(\.bundleID))
        sourceIDs = sourceIDs.filter { rememberedApps.contains($0.key) }
    }

    public mutating func discardUnavailableSources(availableIDs: Set<String>) {
        sourceIDs = sourceIDs.filter { availableIDs.contains($0.value) }
    }
}
