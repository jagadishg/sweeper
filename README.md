<p align="center"><img src="Resources/AppIcon.png" width="128" alt="Sweeper icon"></p>

# Sweeper

[jagadishg.github.io/sweeper](https://jagadishg.github.io/sweeper/)

A native macOS app to see what's eating your disk and reclaim space safely.

- **Disk map** – scan any folder or volume, drill down with a sunburst chart and a sorted size list.
- **Junk cleanup** – caches, logs, Xcode DerivedData/Archives/DeviceSupport, unavailable simulators, npm/Gradle/pip/Homebrew/CocoaPods caches, stray `node_modules`, Trash.
- **Large & old files** – find big files or ones you haven't opened in months.

> [!WARNING]
> Sweeper is an early experiment and has not been widely tested. To avoid losing anything you care about:
>
> - Keep a current Time Machine backup before you clean.
> - Review every selected item. Expand each category, and use Reveal in Finder if a name is unfamiliar.
> - Cleaned items move to the Trash. Leave them there until you have confirmed your apps and projects still work, then empty it.
> - Two actions are permanent: Empty Trash, and removing unavailable Xcode simulators.

Cleaned items go to the Trash rather than being deleted outright, every action has a review step, and system locations are on a hard denylist.

## Install

```bash
brew install --cask jagadishg/tap/sweeper
```

Or download the latest `Sweeper-vX.Y.Z.zip` from [Releases](../../releases), unzip it and move `Sweeper.app` to `/Applications`.

Release builds are ad-hoc signed, not notarized. The Homebrew cask clears the quarantine flag for you, so it opens normally.

For a manual download, macOS blocks the first launch. On macOS 15 Sequoia and later, right-click → Open no longer works around this. Instead:

1. Open Sweeper once and dismiss the warning.
2. Go to **System Settings → Privacy & Security**, scroll to **Security**, and click **Open Anyway** next to the Sweeper message.
3. Confirm with your password, then open Sweeper again.

Or clear the quarantine flag yourself:

```bash
xattr -dr com.apple.quarantine /Applications/Sweeper.app
```

## Requirements

- macOS 14+
- Swift 6 toolchain (Xcode 16 or newer)

## Build & run

```bash
swift test
scripts/bundle.sh
open build/Sweeper.app
```

For a quick dev loop: `swift run Sweeper`.

The app icon is drawn in code. To regenerate `Resources/AppIcon.icns`:

```bash
swift scripts/make-icon.swift
```

## Releasing

Push a version tag and the Release workflow tests, bundles and publishes a zip to GitHub Releases, then updates the cask in [jagadishg/homebrew-tap](https://github.com/jagadishg/homebrew-tap) (needs a `HOMEBREW_TAP_TOKEN` secret with write access to that repo):

```bash
git tag v0.1.0 && git push origin v0.1.0
```

## Full Disk Access

To measure protected folders (Mail, Safari, some caches) grant Sweeper Full Disk Access in
**System Settings → Privacy & Security → Full Disk Access**. The app shows a banner with a shortcut when access is missing. Sweeper is not sandboxed and is distributed outside the Mac App Store.

## License

MIT
