# Feature Specifications

Each file below describes one feature: what users get, what the app must scan and change, which macOS APIs and permissions it needs, the safety rules, and when the feature counts as done. Priorities come from the [popularity research](../research/cleanmymac-analysis.md).

| # | Feature | Priority | Milestone |
|---|---|---|---|
| 01 | [System Junk Cleanup](01-system-junk.md) (incl. developer junk, Trash) | P0 | v0.1 |
| 02 | [App Uninstaller & Leftovers](02-app-uninstaller.md) | P0 | v0.1 |
| 03 | [Space Lens: Disk Visualizer](03-space-lens.md) | P0 | v0.1 |
| 04 | [Large & Old Files](04-large-old-files.md) | P0 | v0.1 |
| 05 | [Smart Care: One-Click Scan](05-smart-care.md) | P1 | v0.2 |
| 06 | [Duplicates & Similar Photos](06-duplicates-similar-photos.md) | P1 | v0.2 |
| 07 | [Privacy Cleanup & App Permissions](07-privacy.md) | P1 | v0.2 |
| 08 | [Performance: Login Items & Maintenance](08-performance.md) | P1 | v0.2 |
| 09 | [Menu Bar Monitor](09-menu-bar-monitor.md) (incl. speed test, devices) | P2 | v0.3 |
| 10 | [App Updater](10-app-updater.md) | P2 | v0.3 |
| 11 | [Security Audit](11-security-audit.md) | P2 | v0.4 |
| 12 | [Cloud Cleanup](12-cloud-cleanup.md) | P3 | v0.4 |
| 13 | [Extensions Manager](13-extensions-manager.md) | P3 | v0.4 |

## Requirements shared by every feature

Each spec relies on the rules below and does not repeat them.

### S1. Safety model (non-negotiable)

1. **Scan, then review, then act.** No scan ever modifies anything. Every destructive action shows the exact list of items and the total size first.
2. **Move to Trash by default** (`FileManager.trashItem`). Permanent deletion is opt-in per action and needs a second confirmation.
3. **Undo journal.** Every action is appended to `~/Library/Application Support/<App>/journal/` (JSON lines: timestamp, rule id, original path, Trash path, size). "Undo last cleanup" restores items from the Trash.
4. **Protected paths.** A hard-coded denylist inside the core library that no rule or user setting can override: `/System`, `/bin`, `/sbin`, `/usr` (except `/usr/local`), `/private/var/db` (except specific receipts reads), `/Library/Apple`, the contents of any `.app` bundle (only whole bundles may be removed), `~/Library/Keychains`, `~/Library/Mobile Documents` (handled only by Cloud Cleanup), the user's home folder itself, and any volume root.
5. **Running-app guard.** A rule that targets an app's data (`requiresAppClosed: <bundle id>`) is skipped while that app runs (`NSRunningApplication`), and the UI offers "Quit and clean".
6. **Open-file guard.** Skip files that a process holds open (`proc_listpidspath`).
7. **Safety levels.** Each rule is `safe` (preselected), `review` (shown but unselected), or `expert` (hidden unless Expert mode is on).
8. **Dry run.** The CLI and UI can show what *would* happen; tests run every rule against a fake home directory.

### S2. Permissions

| Permission | Why | How |
|---|---|---|
| **Full Disk Access** | Read Safari, Mail, Messages, containers, TCC, iOS backups | Onboarding screen with a deep link to `x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles`; detect it by trying to read `~/Library/Safari/Bookmarks.plist` (or another TCC-protected file) |
| **App Management** (macOS 13+) | Delete or modify other apps in `/Applications` | Requested on first uninstall; explain the prompt first |
| **Photos** | Similar Photos inside the Photos library | PhotoKit authorization, only when the user opens that feature |
| **Notifications** | Scheduled scan results, menu bar alerts | `UNUserNotificationCenter` |
| **Admin (privileged helper)** | System caches and logs, maintenance commands, LaunchDaemons | `SMAppService.daemon` with an XPC helper and a small, validated command set (see the [plan](../PLAN.md#privileged-helper)) |

The app works without each optional permission and shows what is missing.

### S3. Rule-driven cleaning

Cleanup targets are **data, not code**. They are YAML files in `Sources/CleanerKit/Rules/` (plus user overrides in `~/Library/Application Support/Cleaner/Rules/`) that the core engine loads. This lets the community add and fix targets through pull requests without writing Swift. Schema (simplified):

```yaml
id: xcode.derived-data
name: Xcode Derived Data
category: developer          # system | user | browser | developer | app | logs | trash
description: Build intermediates. Xcode regenerates them on the next build.
safety: safe                 # safe | review | expert
requiresRoot: false
requiresAppClosed: com.apple.dt.Xcode
targets:
  - path: ~/Library/Developer/Xcode/DerivedData/*
    minAgeDays: 0
exclude: []
action: trash                # trash | delete | command
```

Command-type rules (for example `xcrun simctl delete unavailable`, `brew cleanup`, `docker system prune`) run only when the tool exists. The UI always shows the exact command first.

### S4. UX conventions

- The sidebar matches the feature modules (from v1.1: seven areas, each holding its tools; see [D2](../design/ui-redesign-plan.md#decisions)). Each module has the states **Intro → Scanning (progress, cancellable) → Results (grouped, selectable, sized) → Done (summary and Undo)**.
- Sizes use `ByteCountFormatter` and report **allocated size**, not logical size.
- Every result row has "Reveal in Finder", "Quick Look" and "Why is this here?" (the rule description).
- The app is fully VoiceOver-labelled, keyboard-navigable, and localized with String Catalogs. It works in light and dark mode. From v1.1, immersive screens use dark scenes in both appearances, with fallbacks for Increase Contrast and Reduce Transparency, and native surfaces (Settings, alerts, menus) follow the system ([D1](../design/ui-redesign-plan.md#decisions)).

### S5. Performance budgets

- A junk scan of a typical home folder finishes in **< 10 s**, and a full-disk Space Lens scan of 1 TB with about 2M files in **< 60 s** on Apple Silicon.
- UI stays responsive during scans (all work happens in Swift concurrency tasks off the main actor), and every scan can be cancelled.
- Memory stays under 500 MB during the largest scans.

## Features we deliberately will not build

| Feature | Reason |
|---|---|
| Remove app language files / thin universal binaries | Modifying a signed `.app` breaks its code signature; macOS App Management blocks it, and the apps may refuse to launch |
| Secure "Shredder" | Overwriting does not reliably erase data on SSD/APFS. We point users to FileVault and offer a plain "force delete" |
| Email unsubscribe | Requires mailbox credentials; does not fit a local, privacy-first tool |
| "Repair disk permissions" | Obsolete since OS X 10.11 (SIP) |
| RAM "booster" running constantly | No real benefit; `purge` remains available as a one-off maintenance task with an honest description |
| Real-time antivirus kernel/ES client | Needs Apple's restricted Endpoint Security entitlement; may come later |
