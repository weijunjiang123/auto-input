# Single Window Settings Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a single-window two-page AutoInput settings experience with simplified rule management, richer appearance settings, and real launch-at-login support.

**Architecture:** Extend `AutoInputConfig` with new preference enums and defaults, then keep `AppDelegate` responsible for app-wide effects such as status item icon and Login Items. `SettingsWindowController` owns page navigation inside one `NSWindow` and rebuilds the content for either the rules page or settings page.

**Tech Stack:** Swift 6, AppKit, AutoInputCore JSON config, macOS ServiceManagement, shell-based core tests via `swift run AutoInputCoreTests`.

---

## File Structure

- Modify `.gitignore` to ignore `.superpowers/` visual mockup artifacts.
- Modify `Package.swift` to link `ServiceManagement` for the AppKit executable.
- Modify `Sources/AutoInputCore/AppRule.swift` to add preference enums and config fields.
- Modify `Tests/AutoInputCoreTests/RuleResolutionTests.swift` to cover legacy defaults and JSON round trips for new preferences.
- Create `Sources/AutoInput/LoginItemManager.swift` to isolate macOS Login Items calls from `AppDelegate`.
- Modify `Sources/AutoInput/AppDelegate.swift` to route rules/settings pages separately, apply status icon preference, and synchronize launch at login.
- Modify `Sources/AutoInput/SettingsWindowController.swift` to add page navigation, remove default input source from the rules page, and build the dedicated settings page.
- Modify `Sources/AutoInput/SettingsStyle.swift` and `Sources/AutoInput/RuleRowView.swift` only as needed for accent/density styling.

---

### Task 1: Config Preferences

**Files:**
- Modify: `Sources/AutoInputCore/AppRule.swift`
- Test: `Tests/AutoInputCoreTests/RuleResolutionTests.swift`

- [ ] **Step 1: Write failing tests for legacy defaults**

Add a test that decodes legacy JSON with no new fields and expects defaults:

```swift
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

    let config = try JSONDecoder().decode(AutoInputConfig.self, from: Data(json.utf8))

    expectEqual(config.launchAtLogin, false, "missing launch at login should default off")
    expectEqual(config.accentColor, .system, "missing accent color should default to system")
    expectEqual(config.interfaceDensity, .comfortable, "missing density should default comfortable")
    expectEqual(config.statusBarIcon, .keyboard, "missing status icon should default keyboard")
}
```

- [ ] **Step 2: Write failing test for JSON round trip**

Add a test that saves and loads non-default preferences:

```swift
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
```

- [ ] **Step 3: Run tests and verify failure**

Run:

```bash
env SWIFTPM_CACHE_PATH=/Users/weijun/Project/auto-input/.build/swiftpm-cache CLANG_MODULE_CACHE_PATH=/Users/weijun/Project/auto-input/.build/module-cache swift run AutoInputCoreTests
```

Expected: compile failure because `launchAtLogin`, `AppAccentColor`, `AppInterfaceDensity`, and `AppStatusBarIcon` do not exist.

- [ ] **Step 4: Implement minimal config fields**

Add codable, equatable enums:

```swift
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
```

Add fields to `AutoInputConfig`, initializer parameters with defaults, coding keys, decoder defaults, and `.empty`.

- [ ] **Step 5: Run tests and verify pass**

Run the same `swift run AutoInputCoreTests` command.

Expected: all tests pass.

---

### Task 2: Launch At Login And App-Wide Appearance Wiring

**Files:**
- Modify: `Package.swift`
- Create: `Sources/AutoInput/LoginItemManager.swift`
- Modify: `Sources/AutoInput/AppDelegate.swift`

- [ ] **Step 1: Link ServiceManagement**

Add `.linkedFramework("ServiceManagement")` to the `AutoInput` executable target.

- [ ] **Step 2: Create LoginItemManager**

Create:

```swift
import Foundation
import ServiceManagement

@MainActor
final class LoginItemManager {
    func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}
```

- [ ] **Step 3: Update AppDelegate dependencies and routing**

Add `private let loginItemManager = LoginItemManager()`.

Replace the single `openSettings(_:)` concept with `openRules(_:)`, `openSettings(_:)`, and a shared helper that accepts `SettingsWindowController.Page`.

- [ ] **Step 4: Apply status item icon preference**

Add an `applyStatusItemIcon()` helper that maps `.keyboard` to `keyboard`, `.sparkles` to `sparkles`, and `.text` to a short `AI` title with no image.

- [ ] **Step 5: Synchronize launch at login on config changes**

In `updateConfig(_:)`, detect changes to `launchAtLogin`. Attempt `loginItemManager.setEnabled(nextConfig.launchAtLogin)` before saving. On error, restore the previous value in `config`, set `statusMessage`, and reload the settings window.

- [ ] **Step 6: Build to verify compile**

Run:

```bash
env SWIFTPM_CACHE_PATH=/Users/weijun/Project/auto-input/.build/swiftpm-cache CLANG_MODULE_CACHE_PATH=/Users/weijun/Project/auto-input/.build/module-cache swift build
```

Expected: build succeeds.

---

### Task 3: Single Window Two-Page UI

**Files:**
- Modify: `Sources/AutoInput/SettingsWindowController.swift`
- Modify: `Sources/AutoInput/RuleRowView.swift`
- Modify: `Sources/AutoInput/SettingsStyle.swift`

- [ ] **Step 1: Add page state**

Add:

```swift
enum Page {
    case rules
    case settings
}
```

Store `private var page: Page = .rules`, expose `func show(page: Page)`, and rebuild the root content when page changes.

- [ ] **Step 2: Remove default input source from rules page**

Delete `makeDefaultCard()` from the rules-page stack. Keep `defaultPopup` for the settings page only.

- [ ] **Step 3: Simplify rules header**

Make the rules header show title/subtitle, enabled badge, and an icon-only settings button. The settings button calls `show(page: .settings)`.

- [ ] **Step 4: Build settings page groups**

Add settings-page builders for:

- Header with back button.
- Appearance group with display mode, accent color, density, status bar icon.
- General group with enable service and launch at login switches.
- Input group with default input source and refresh button.

- [ ] **Step 5: Wire settings controls to config**

Each control updates `config`, calls `onChange(config)`, and reloads controls. Appearance controls call the same behavior previously used by `appearanceChanged`.

- [ ] **Step 6: Apply density and accent lightly**

Use `config.interfaceDensity` to choose rule row height and vertical spacing. Use `config.accentColor` for badge/symbol tint where AppKit allows explicit color without fighting system accent behavior.

- [ ] **Step 7: Build to verify compile**

Run the same `swift build` command.

Expected: build succeeds.

---

### Task 4: Final Verification

**Files:**
- Verify all modified files.

- [ ] **Step 1: Run core tests**

Run:

```bash
env SWIFTPM_CACHE_PATH=/Users/weijun/Project/auto-input/.build/swiftpm-cache CLANG_MODULE_CACHE_PATH=/Users/weijun/Project/auto-input/.build/module-cache swift run AutoInputCoreTests
```

Expected: all tests pass.

- [ ] **Step 2: Run build**

Run:

```bash
env SWIFTPM_CACHE_PATH=/Users/weijun/Project/auto-input/.build/swiftpm-cache CLANG_MODULE_CACHE_PATH=/Users/weijun/Project/auto-input/.build/module-cache swift build
```

Expected: build succeeds.

- [ ] **Step 3: Inspect git diff**

Run:

```bash
git diff -- .gitignore Package.swift Sources Tests docs/superpowers/plans/2026-05-06-single-window-settings.md
```

Expected: diff only contains the planned settings work and ignored visual-companion artifact path.
