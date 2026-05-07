import Foundation
import Sparkle

@MainActor
struct UpdateSettingsState {
    var isConfigured: Bool
    var canCheckForUpdates: Bool
    var automaticallyChecksForUpdates: Bool
    var automaticallyDownloadsUpdates: Bool
    var currentVersion: String
    var statusText: String

    static var unavailable: UpdateSettingsState {
        UpdateSettingsState(
            isConfigured: false,
            canCheckForUpdates: false,
            automaticallyChecksForUpdates: false,
            automaticallyDownloadsUpdates: false,
            currentVersion: "未知",
            statusText: "更新检查不可用"
        )
    }
}

@MainActor
final class UpdateManager: NSObject {
    private enum Defaults {
        static let missingPublicKey = "__SPARKLE_PUBLIC_ED_KEY__"
        static let missingFeedURL = "__SPARKLE_FEED_URL__"
    }

    private let updaterController = SPUStandardUpdaterController(
        startingUpdater: false,
        updaterDelegate: nil,
        userDriverDelegate: nil
    )
    private var hasStarted = false
    private var startupError: String?

    var state: UpdateSettingsState {
        let configured = isConfigured
        return UpdateSettingsState(
            isConfigured: configured,
            canCheckForUpdates: configured && updaterController.updater.canCheckForUpdates,
            automaticallyChecksForUpdates: configured && updaterController.updater.automaticallyChecksForUpdates,
            automaticallyDownloadsUpdates: configured && updaterController.updater.automaticallyDownloadsUpdates,
            currentVersion: currentVersion,
            statusText: statusText(isConfigured: configured)
        )
    }

    func startIfConfigured() {
        guard !hasStarted else { return }
        guard isConfigured else { return }

        do {
            try updaterController.updater.start()
            hasStarted = true
            startupError = nil
        } catch {
            startupError = "更新检查启动失败：\(error.localizedDescription)"
        }
    }

    func checkForUpdates(_ sender: Any?) {
        startIfConfigured()
        guard isConfigured else { return }
        updaterController.checkForUpdates(sender)
    }

    func setAutomaticallyChecksForUpdates(_ enabled: Bool) {
        guard isConfigured else { return }
        updaterController.updater.automaticallyChecksForUpdates = enabled
    }

    func setAutomaticallyDownloadsUpdates(_ enabled: Bool) {
        guard isConfigured else { return }
        updaterController.updater.automaticallyDownloadsUpdates = enabled
    }

    private var currentVersion: String {
        let bundle = Bundle.main
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String

        switch (version?.isEmpty == false ? version : nil, build?.isEmpty == false ? build : nil) {
        case let (version?, build?):
            return "\(version) (\(build))"
        case let (version?, nil):
            return version
        case let (nil, build?):
            return build
        case (nil, nil):
            return "未知"
        }
    }

    private var isConfigured: Bool {
        guard let feed = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String,
              !feed.isEmpty,
              feed != Defaults.missingFeedURL else {
            return false
        }

        guard let publicKey = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String,
              !publicKey.isEmpty,
              publicKey != Defaults.missingPublicKey else {
            return false
        }

        return true
    }

    private func statusText(isConfigured: Bool) -> String {
        if let startupError {
            return startupError
        }

        if isConfigured {
            return "通过 Sparkle 安全检查 GitHub Release"
        }

        return "本地构建未配置更新密钥"
    }
}
