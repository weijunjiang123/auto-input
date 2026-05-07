# Sparkle Updates Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add Sparkle 2 based update checking, downloading, and release appcast publishing to AutoInput.

**Architecture:** Add Sparkle as a SwiftPM dependency and isolate updater control in `UpdateManager`. Settings and status menu call closures owned by `AppDelegate`. Packaging writes Sparkle metadata into `Info.plist`, and release CI generates `appcast.xml` from signed artifacts.

**Tech Stack:** Swift 6, AppKit, Sparkle 2, SwiftPM, GitHub Actions, shell packaging.

---

### Task 1: Sparkle Dependency And Manager

**Files:**
- Modify: `Package.swift`
- Create: `Sources/AutoInput/UpdateManager.swift`
- Modify: `Sources/AutoInput/AppDelegate.swift`

- [ ] Add Sparkle through SwiftPM and link the `Sparkle` product to `AutoInput`.
- [ ] Create `UpdateManager` around `SPUStandardUpdaterController`.
- [ ] Start Sparkle only when `SUFeedURL` and `SUPublicEDKey` are present and non-placeholder.
- [ ] Expose current version, automatic check/download preferences, and manual check action.

### Task 2: Settings And Menu UI

**Files:**
- Modify: `Sources/AutoInput/SettingsWindowController.swift`
- Modify: `Sources/AutoInput/MenuPopoverView.swift`
- Modify: `Sources/AutoInput/SettingsSupportViews.swift`

- [ ] Add update state/actions closures to the settings controller.
- [ ] Add an "更新" settings group with version, automatic checks, automatic downloads, and manual check button.
- [ ] Disable update controls when Sparkle metadata is not configured.
- [ ] Add "检查更新..." to the status menu.

### Task 3: Packaging And Release

**Files:**
- Modify: `Scripts/build_app.sh`
- Modify: `Scripts/build_dmg.sh`
- Modify: `.github/workflows/release.yml`
- Modify: `.github/workflows/build.yml`
- Modify: `README.md`

- [ ] Write Sparkle Info.plist keys during app packaging.
- [ ] Generate release checksums in one `checksums.txt` file.
- [ ] Generate and upload `appcast.xml` in the release workflow when `SPARKLE_PRIVATE_KEY` is configured.
- [ ] Document required Sparkle keys and GitHub Secrets.

### Task 4: Verification

**Files:**
- Test: `Tests/AutoInputCoreTests/RuleResolutionTests.swift`
- Build: whole package

- [ ] Run `swift run AutoInputCoreTests`.
- [ ] Run `swift build`.
- [ ] Run `Scripts/build_app.sh`.
- [ ] Run `zsh Scripts/build_dmg.sh`.
- [ ] Inspect `dist/AutoInput.app/Contents/Info.plist` for Sparkle metadata.
