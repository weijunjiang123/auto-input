# Repository Guidelines

## Project Structure & Module Organization

This is a SwiftPM macOS menu bar app. `Sources/AutoInput` contains the AppKit/SwiftUI app, menu bar UI, input-source switching, login item support, settings window, and Sparkle update integration. `Sources/AutoInputCore` holds reusable domain logic such as app-rule matching and configuration storage. Tests live in `Tests/AutoInputCoreTests`. Packaging scripts are in `Scripts`, release assets are in `assets`, and design/implementation notes are kept under `docs/superpowers`.

## Build, Test, and Development Commands

Use local SwiftPM caches inside the repo to avoid polluting global cache state:

```bash
export SWIFTPM_CACHE_PATH="$PWD/.build/swiftpm-cache"
export CLANG_MODULE_CACHE_PATH="$PWD/.build/module-cache"
swift build --product AutoInput
```

`swift build --product AutoInput` builds the app executable. `swift run AutoInputCoreTests` runs the lightweight core test executable. `Scripts/build_app.sh` creates `dist/AutoInput.app` and embeds Sparkle. `Scripts/build_dmg.sh` creates a distributable DMG. `Scripts/generate_appcast.sh` generates Sparkle update metadata and requires `SPARKLE_PRIVATE_KEY` plus `DMG_PATH`.

## Coding Style & Naming Conventions

Follow standard Swift API Design Guidelines with 4-space indentation. Use `UpperCamelCase` for types (`AppRule`, `SettingsWindowController`) and `lowerCamelCase` for properties, functions, and local variables. Keep UI code in `Sources/AutoInput` and move pure rule/config behavior into `AutoInputCore` so it remains testable. Prefer small SwiftUI/AppKit support views over large monolithic controllers.

## Testing Guidelines

Core behavior is tested through the `AutoInputCoreTests` executable target. Add tests near related coverage in `Tests/AutoInputCoreTests`, using descriptive function names such as `testDefaultRuleFallback`. Focus tests on rule resolution, config persistence behavior, and edge cases that do not require macOS UI automation. Run `swift run AutoInputCoreTests` before opening a PR.

## Commit & Pull Request Guidelines

Recent history uses short imperative or conventional-style subjects, for example `feat: add single-window settings page`, `docs: design single window settings page`, and `update to 0.1.3`. Keep commits focused and mention the affected area when useful.

Pull requests should describe the behavior change, list verification commands run, and include screenshots for visible UI changes. Link related issues or design notes when available. For release work, ensure version changes, tags, Sparkle keys, and generated artifacts follow the README release workflow.

## Security & Configuration Tips

Do not commit Sparkle private keys, Developer ID credentials, or generated local config from `~/Library/Application Support/AutoInput/config.json`. Public Sparkle keys may be injected with `SPARKLE_PUBLIC_ED_KEY` during packaging.
