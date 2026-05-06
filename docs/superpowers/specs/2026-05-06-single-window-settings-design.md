# Single Window Settings Design

## Goal

AutoInput should keep one application window, but split it into two clear pages: a simplified rule-management page and a dedicated settings page. The settings page owns global preferences such as appearance, launch at login, service enablement, and default input source. The status bar "设置..." entry should open the settings page directly, while the status bar "规则管理" entry and first launch should open the rule-management page.

## Current State

`SettingsWindowController` currently mixes rule management with global preferences. The header contains the service switch, enabled badge, and appearance picker. The main page also contains the default input source selector and the rules list. `AppDelegate.openSettings(_:)` always shows the same page, and both status-bar entries point to it. Appearance mode is already persisted in `AutoInputConfig`; launch at login is not.

## Proposed UX

The window remains a single `NSWindow` titled `AutoInput`. Inside the same window, `SettingsWindowController` switches between:

- **Rules page:** focused on per-app rules. It shows the title "规则管理", a compact enabled/pause badge, a gear button that navigates to settings, search, add/remove controls, the rules list, and the bottom status line.
- **Settings page:** focused on global configuration. It shows a back button, the title "设置", grouped preference sections, and the same bottom status line.

The rules page removes the default input source selector. Default input source is configured only in the settings page.

## Settings Content

The settings page contains these groups:

- **外观**
  - Display mode: `跟随系统`, `浅色`, `深色`.
  - Accent color behavior: `跟随系统` or a small fixed palette using native-looking swatches.
  - Interface density: `舒适` or `紧凑`, used to reduce row spacing for users who prefer denser rule lists.
  - Status bar icon style: `键盘`, `魔棒`, or `文字`, used by `AppDelegate` when configuring the `NSStatusItem`.
- **通用**
  - Enable AutoInput service.
  - Launch at login, backed by macOS Login Items via `ServiceManagement.SMAppService.mainApp`.
- **输入法**
  - Default input source.
  - Refresh input source list.

All settings apply immediately and are saved through the existing `AutoInputConfig` flow. If launch-at-login registration or unregistration fails, the window status line shows a concise failure message and the config is rolled back to the last known valid state for that switch.

## Data Model

`AutoInputConfig` adds:

- `launchAtLogin: Bool`, default `false` for legacy configs.
- `accentColor: AppAccentColor`, default `.system`.
- `interfaceDensity: AppInterfaceDensity`, default `.comfortable`.
- `statusBarIcon: AppStatusBarIcon`, default `.keyboard`.

The existing `appearanceMode` remains unchanged. Existing config files must decode successfully with defaults for the new fields, and config round trips must preserve them.

## AppDelegate Responsibilities

`AppDelegate` should expose separate navigation intents:

- Open rules page.
- Open settings page.

Both use the existing singleton `SettingsWindowController`. The status-bar popover maps "规则管理" to the rules page and "设置..." to the settings page. First launch and app reopen default to the rules page.

`AppDelegate` also applies visual preferences that live outside the settings window:

- Apply `appearanceMode` to `NSApp.appearance`.
- Apply `statusBarIcon` to `statusItem.button`.
- Synchronize launch at login when the setting changes.

## SettingsWindowController Responsibilities

`SettingsWindowController` owns the in-window page state. It should rebuild or switch its content when navigating between rules and settings pages. It should keep the existing rule-list behavior, search, add/remove application popover, and status handling.

The controller should avoid duplicating configuration state. Controls update the local `config`, call `onChange`, and then reload from the latest config, following the existing pattern.

## Visual Direction

The visual mockup approved on May 6, 2026 uses calm AppKit styling:

- One window, not multiple floating preference windows.
- Low-density title area on the rules page.
- Small icon-only settings button on the rules page.
- Grouped rows on the settings page with native controls and modest 8px corner radii.
- No hero or marketing layout.
- Cards only for grouped controls and rule rows, not nested decorative surfaces.

The rules page should feel lighter than the current page because appearance and default input controls move out of it.

## Testing

Core model tests should cover legacy decode defaults and JSON round trips for new fields. UI wiring is AppKit-heavy, so compile verification is required after implementation. Manual verification should confirm:

- Rules page no longer shows default input source.
- Settings page shows default input source and appearance customization.
- Status-bar "规则管理" opens rules page.
- Status-bar "设置..." opens settings page.
- Launch-at-login failures show a status message rather than silently losing the user's action.
