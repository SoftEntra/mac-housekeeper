<div align="center">

<img src="website/assets/icon-512.png" width="128" alt="Mac Housekeeper icon">

# Mac Housekeeper

**A cleaner Mac. Nothing lost.**

A free, open-source, privacy-first maintenance app for macOS. It cleans junk, fully uninstalls apps, visualizes disk usage, finds duplicates and similar photos, manages login items and keeps your Mac healthy. It has **no telemetry and no subscription, and nothing is deleted without your review**.

[![Download for Mac](https://img.shields.io/badge/Download_for_Mac-7b5cff?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/SoftEntra/mac-housekeeper/releases/latest)

[![Latest release](https://img.shields.io/github/v/release/SoftEntra/mac-housekeeper?color=7b5cff)](https://github.com/SoftEntra/mac-housekeeper/releases/latest)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue)](LICENSE)
[![GitHub stars](https://img.shields.io/github/stars/SoftEntra/mac-housekeeper?style=flat&color=f5b301)](https://github.com/SoftEntra/mac-housekeeper/stargazers)

[Website](https://www.softentra.com/apps/mac-housekeeper) · [All releases](https://github.com/SoftEntra/mac-housekeeper/releases) · [Report a problem](https://github.com/SoftEntra/mac-housekeeper/issues/new/choose)

![Mac Housekeeper: the Checkup screen](website/screenshots/smartCare.jpg)

</div>

> **Status:** all planned features (v0.1–v0.4) are implemented. Testing and hardening for v1.0 come next. Expect rough edges.

## Install

1. Download the DMG from the [latest release](https://github.com/SoftEntra/mac-housekeeper/releases/latest) and open it.
2. Drag **Mac Housekeeper** onto **Applications**.
3. Open the app. It isn't notarized by Apple yet, so macOS blocks it the first time: go to **System Settings › Privacy & Security › Open Anyway**.

## Screenshots

| | | |
|---|---|---|
| ![Checkup scanning](website/screenshots/smartCare-scanning.jpg) | ![System Junk](website/screenshots/junk.jpg) | ![Security Audit](website/screenshots/security.jpg) |
| ![Maintenance](website/screenshots/maintenance.jpg) | ![System Monitor](website/screenshots/monitor.jpg) | ![Similar Photos](website/screenshots/similarPhotos.jpg) |

## Features

| Area | Module | What it does |
|---|---|---|
| ✨ | **Smart Care** | One-click scan of everything below. Cleans only *safe* junk; the rest are recommendations. Optional scheduled scans with notifications |
| Cleanup | **System Junk** | User/system caches, logs, crash reports, Trash, old installers, Mail downloads, iOS firmware, Time Machine snapshots, and **developer junk** (Xcode, Homebrew, npm, Yarn, pnpm, pip, CocoaPods, Gradle, Go, Cargo, JetBrains, VS Code, Docker) |
| Applications | **Uninstaller** | Removes apps along with their preferences, caches, containers, launch agents and receipts. Also resets apps, finds leftovers of deleted apps, unused apps and installers, and uninstalls Homebrew apps with `--zap`. Drop an app on the window to remove it |
| | **Updater** | Opt-in update checks via Sparkle feeds, the App Store, Homebrew and GitHub. Sparkle updates are verified with EdDSA and the same Team ID before installing |
| | **Extensions** | App extensions, Spotlight/Quick Look plug-ins, preference panes, internet and audio plug-ins, system extensions, browser extensions |
| Files | **Space Lens** | Fast parallel disk scanner with an interactive sunburst map and list view |
| | **Large & Old Files** | Spotlight-powered search by size, kind and last-opened date |
| | **Duplicates** | Staged hashing (size → partial → full SHA-256) and auto-select rules. One copy is always kept |
| | **Similar Photos** | On-device Vision feature prints for folders and the Photos library. The best shot is kept |
| | **Cloud Cleanup** | Frees local copies of iCloud Drive, Dropbox, Google Drive and OneDrive files while keeping them in the cloud |
| Protection | **Privacy** | Per-browser history, cookies (with an allowlist), cache, autofill and sessions for Safari, Chromium browsers and Firefox. Also recent items, Quick Look cache and saved Wi-Fi networks |
| | **App Permissions** | Shows which apps can use your camera, microphone, screen, files and more. Reset a permission or open its Settings pane |
| | **Security Audit** | Persistence items, code signatures, browser extensions, shell profile injections, configuration profiles and SIP/Gatekeeper/FileVault/firewall status, plus open adware rules. Problem items can be quarantined (undoable) |
| Performance | **Login Items** | Every launch agent, daemon, helper and login item, with signer and status. Enable, disable or remove them |
| | **Maintenance** | Flush DNS, reindex Spotlight, rebuild Launch Services, thin snapshots, verify disk, clear font caches, free RAM. Each comes with an honest description |
| | **System Monitor** | CPU, memory pressure, disk, network, battery health, top processes, connected devices, speed test (`networkQuality`), and a menu bar popover with alerts |

## Safety

- **Scan, review, then act.** Scans never change anything.
- **Moved to the Trash** by default. Every action is logged to a journal and can be **undone** (⌘Z or History).
- A hard-coded **protected-path list** (system, keychains, iCloud, Photos, Mail…) that no rule can override.
- Apps must be **closed** before their data is cleaned.
- Cleanup targets are **readable YAML rules** in [`Sources/CleanerKit/Rules`](Sources/CleanerKit/Rules).
- The optional **admin helper** only runs a fixed list of tasks, re-validates every path and accepts only Mac Housekeeper itself as a client.
- **No telemetry.** The only network features are opt-in update checks and the speed test.

## Build

Requirements: macOS 14+, Xcode 16+, [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
make app      # → .build/xcode/Build/Products/Debug/Mac Housekeeper.app
make cli      # → .build/release/cleaner
```

### Command line

```sh
cleaner care                       # Smart Care summary
cleaner junk --dry-run             # what would be cleaned
cleaner junk --clean               # clean safe junk (asks first)
cleaner uninstall "Some App" --dry-run
cleaner du ~ --depth 2
cleaner large --min 1G --older 6m
cleaner dupes ~/Downloads
cleaner login-items
cleaner security --level quick
cleaner monitor --speed-test
cleaner undo                       # restore the last cleanup
```

Every listing command supports `--json`.

## Documents

- [Research: CleanMyMac feature analysis & popularity](docs/research/cleanmymac-analysis.md)
- [Feature specifications](docs/features/README.md)
- [Build plan & architecture](docs/PLAN.md)
- [Contributing](CONTRIBUTING.md) · [Security policy](SECURITY.md) · [Code of conduct](CODE_OF_CONDUCT.md)

## License

[GPL-3.0](LICENSE). Mac Housekeeper is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License, version 3.
