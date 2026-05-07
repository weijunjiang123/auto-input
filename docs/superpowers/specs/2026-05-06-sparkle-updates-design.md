# Sparkle Updates Design

## Goal

AutoInput should support best-practice macOS updates through Sparkle 2. The app should be able to check GitHub Release updates, optionally download them, and leave installation/relaunch decisions to Sparkle's user-facing update flow.

## Approach

Use Sparkle 2 instead of hand-rolled GitHub API polling. AutoInput will embed Sparkle, expose a "Check for Updates..." action in the menu bar popover and settings window, and use Sparkle's built-in preferences for automatic checking and downloading.

The app bundle will include:

- `SUFeedURL`, pointing to the release appcast.
- `SUPublicEDKey`, provided at package time.
- `SUEnableInstallerLauncherService`, so Sparkle can safely finish privileged replacement when needed.

The private EdDSA key must stay out of git and be configured in GitHub Secrets. Release packaging will generate an appcast from the signed DMG using Sparkle tooling.

## User Experience

Settings gains an "更新" group:

- Current version.
- Automatic update checks.
- Automatic update downloads.
- Check for updates button.

The status menu also gains "检查更新...". Sparkle owns the resulting dialogs, release notes, download, install, relaunch, and permission prompts.

## Release Flow

Release builds still publish DMG and zip artifacts. The workflow also publishes `appcast.xml` alongside the release artifacts. The app reads the appcast through a stable latest-release download URL.

Local builds can omit the Sparkle public key. In that case, update controls stay disabled and the app runs normally without update checks.

## Security

The release workflow signs the appcast enclosure with Sparkle EdDSA. The public key is embedded in the app bundle at package time, while the private key is supplied only through CI secrets.

AutoInput does not silently overwrite itself. Sparkle's signed update flow asks the user before installing or relaunching.
