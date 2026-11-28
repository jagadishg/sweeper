# Sweeper

A native macOS app to see what's eating your disk and reclaim space safely.

- **Disk map** – scan any folder or volume, drill down with a sunburst chart and a sorted size list.
- **Junk cleanup** – caches, logs, Xcode DerivedData/Archives/DeviceSupport, unavailable simulators, npm/Gradle/pip/Homebrew/CocoaPods caches, stray `node_modules`, Trash.
- **Large & old files** – find big files or ones you haven't opened in months.

Everything goes to the Trash (never deleted outright), every action has a review step, and system locations are on a hard denylist.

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

## Full Disk Access

To measure protected folders (Mail, Safari, some caches) grant Sweeper Full Disk Access in
**System Settings → Privacy & Security → Full Disk Access**. The app shows a banner with a shortcut when access is missing. Sweeper is not sandboxed and is distributed outside the Mac App Store.

## License

MIT
