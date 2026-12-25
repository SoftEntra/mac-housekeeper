<div align="center">

<img src="website/assets/icon-512.png" width="128" alt="Mac Housekeeper icon">

# Mac Housekeeper

### The free, open-source Mac cleaner that shows its work

Clear junk, uninstall apps completely, see what fills your disk, find duplicates and check your security.<br>
**16 tools in one native app. No subscription, no account, no telemetry.**

[![Download for Mac](https://img.shields.io/badge/Download_for_Mac-7b5cff?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/SoftEntra/mac-housekeeper/releases/latest)

[![Latest release](https://img.shields.io/github/v/release/SoftEntra/mac-housekeeper?color=7b5cff)](https://github.com/SoftEntra/mac-housekeeper/releases/latest)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black)
![Apple silicon and Intel](https://img.shields.io/badge/Apple_silicon_%2B_Intel-universal-black)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue)](LICENSE)
[![GitHub stars](https://img.shields.io/github/stars/SoftEntra/mac-housekeeper?style=flat&color=f5b301)](https://github.com/SoftEntra/mac-housekeeper)

[Comparison](#how-it-compares) · [Features](#what-it-does) · [Install](#install) · [Safety](#safe-by-design) · [FAQ](#faq) · [Website](https://www.softentra.com/apps/mac-housekeeper)

<a href="https://www.softentra.com/apps/mac-housekeeper#film"><img src="docs/screenshots/video-cover.webp" alt="Watch the Mac Housekeeper video, 1 minute 17 seconds"></a>

</div>

## Why Mac Housekeeper?

A cleaner needs deep access to your Mac, so you should be able to see exactly what it does with it. Most all-in-one cleaners are closed source and paid. Mac Housekeeper is neither.

- 💸 **Free, with nothing held back.** No trial, no locked buttons, no paid tier.
- 🔍 **Every cleanup rule is public.** The 40 junk and browser rules are [plain YAML files](Sources/CleanerKit/Rules) that say what they target and why it is safe.
- ↩️ **Built to be undone.** Files go to the Trash by default, every action is logged, and ⌘Z restores your last cleanup.
- 🙈 **Your data stays on your Mac.** There are no analytics and no crash reporters. Photo analysis runs on your Mac.
- 🧑‍💻 **Knows developer junk.** Xcode, Homebrew, npm, Yarn, pnpm, pip, CocoaPods, Gradle, Go, Cargo, JetBrains, VS Code and Docker.
- 🍎 **Native Swift.** Built with SwiftUI for Apple silicon and Intel, in a download of about 10 MB.

## How it compares

| | **Mac Housekeeper** | [CleanMyMac](https://macpaw.com/cleanmymac) | [Mole](https://mole.fit) | [OnyX](https://www.titanium-software.fr/en/onyx.html) | [Pearcleaner](https://github.com/alienator88/Pearcleaner) |
|---|:---:|:---:|:---:|:---:|:---:|
| **Price** | **Free** | $39.95/year or $119.95 once | App: $19 once<br>CLI: free | Free | Free |
| **Source code** | **Open (GPL-3.0)** | Closed | App: closed<br>CLI: open (GPL-3.0) | Closed | Source-available |
| System junk and caches | ✅ | ✅ | ✅ | ✅ | Partly |
| App uninstaller | ✅ | ✅ | ✅ | ✅ | ✅ |
| App updates | ✅ | ✅ | ✅ | – | ✅ |
| Disk map | ✅ | ✅ | ✅ | – | – |
| Duplicate files | ✅ | ✅ | – | – | – |
| Similar photos | ✅ | ✅ | – | – | – |
| Local copies of cloud files | ✅ | ✅ | – | – | – |
| Login and background items | ✅ | ✅ | ✅ | – | ✅ |
| Maintenance tasks | ✅ | ✅ | ✅ | ✅ | – |
| Live system monitor | ✅ | ✅ | ✅ | – | – |
| Security | Audit | Malware removal | – | – | – |
| Command-line tool | ✅ (build from source) | – | ✅ | – | ✅ |

<sub>Checked on 23 December 2026 against each product's own website, support pages or README. "–" means we didn't find the feature listed there. Prices are for one license in USD and may change. Product names belong to their owners. Spotted a mistake? <a href="https://github.com/SoftEntra/mac-housekeeper/issues/new/choose">Tell us</a> and we'll fix it.</sub>

**When another app may suit you better:** choose CleanMyMac if you want malware removal and an app Apple has already notarized. Mole's CLI is great if you live in the terminal. OnyX has builds for much older versions of macOS.

## See it in action

<img src="docs/screenshots/checkup.webp" alt="The Checkup screen in Mac Housekeeper">

<table>
<tr>
<td width="50%"><img src="docs/screenshots/system-junk.webp" alt="System Junk results, with each category labelled Safe or Review"><br><b>System Junk</b><br>Every category is labelled Safe, Review or Expert. Only safe ones are selected.</td>
<td width="50%"><img src="docs/screenshots/storage-map.webp" alt="Storage Map showing a folder as a sunburst chart"><br><b>Storage Map</b><br>See what fills a disk or folder, then click to dig deeper.</td>
</tr>
<tr>
<td><img src="docs/screenshots/checkup-scanning.webp" alt="A Checkup scan in progress"><br><b>Checkup</b><br>One scan covers junk, security, startup, apps and files.</td>
<td><img src="docs/screenshots/system-monitor.webp" alt="System Monitor with CPU, memory, disk and network"><br><b>System Monitor</b><br>Live CPU, memory, disk, network and battery.</td>
</tr>
<tr>
<td><img src="docs/screenshots/maintenance.webp" alt="Maintenance tasks with descriptions"><br><b>Maintenance</b><br>Each task says what it fixes, and when you don't need it.</td>
<td><img src="docs/screenshots/security-audit.webp" alt="The Security Audit screen"><br><b>Security Audit</b><br>Check what starts by itself and what isn't signed.</td>
</tr>
</table>

## What it does

### ✨ Checkup
One click scans every area below and gives you a clear summary: how much space you can free, what needs a look, and why. It cleans only what is safe; everything else is a recommendation. You can also schedule scans and get a notification when there is something to do.

### 🧹 Cleanup
- **System Junk:** caches, logs, crash reports, Trash, old installers, Mail downloads, iOS firmware, Time Machine local snapshots, browser caches and developer junk.
- **Cloud Space:** removes the local copies of iCloud Drive, Dropbox, Google Drive and OneDrive files while keeping them in the cloud.

### 📦 Applications
- **Uninstaller:** dragging an app to the Trash leaves files behind. This removes its preferences, caches, containers, launch agents and receipts too. It also resets misbehaving apps, finds leftovers of apps you already deleted, and uninstalls Homebrew apps with `--zap`.
- **Updater:** checks Sparkle feeds, the App Store, Homebrew and GitHub when you ask it to. Sparkle updates are verified before they are installed.
- **Extensions:** lists app extensions, Spotlight and Quick Look plug-ins, preference panes, audio plug-ins, system extensions and browser extensions.

### 🗂️ My Files
- **Large & Old Files:** search by size, kind and when you last opened them.
- **Duplicates:** compares content, not names, using SHA-256. One copy is always kept.
- **Similar Photos:** groups bursts and near-duplicates in folders or your Photos library, and keeps the best shot.

### 🗺️ Storage Map
An interactive map of any disk or folder. In [our benchmarks](docs/BENCHMARKS.md), it mapped a full disk with 2 million files in under a minute on an Apple silicon Mac.

### 🛡️ Protection
- **Security Audit:** startup items, code signatures, browser extensions, shell profiles, configuration profiles, and the state of SIP, Gatekeeper, FileVault and the firewall. Suspicious items can be quarantined, and that can be undone.
- **Privacy:** clears history, cookies (with an allowlist), cache, autofill and sessions for Safari, Chromium browsers and Firefox.
- **App Permissions:** shows which apps can use your camera, microphone, screen and files.

### ⚡ Performance
- **Login Items:** every launch agent, daemon, helper and login item, with who signed it. Enable, disable or remove them.
- **Maintenance:** flush DNS, reindex Spotlight, rebuild Launch Services, thin snapshots, verify the disk and clear font caches.
- **System Monitor:** CPU, memory pressure, disk, network, battery health, connected devices and a speed test, plus a menu bar view with alerts.

## Safe by design

- **Scan, review, then act.** Scans never change anything. You see the results first.
- **Trash first.** Files are moved to the Trash by default, logged in History, and can be restored with Undo.
- **Protected places.** System files, keychains, Mail, Messages and SSH keys are blocked in code. No cleanup rule can override that.
- **Apps must be closed** before their data is cleaned, and files in use are skipped.
- **A limited admin helper.** It is optional, runs only a fixed list of tasks, checks every path again, and accepts requests only from Mac Housekeeper.
- **No telemetry.** The only network features are update checks, which are opt-in, and the speed test.

## Install

1. Download the DMG from the [latest release](https://github.com/SoftEntra/mac-housekeeper/releases/latest) and open it.
2. Drag **Mac Housekeeper** onto **Applications**.
3. Open the app. It isn't notarized by Apple yet, so macOS blocks it the first time: go to **System Settings › Privacy & Security › Open Anyway**.
4. Follow the welcome guide to turn on Full Disk Access, then run your first Checkup.

Requires macOS 14 Sonoma or newer, on Apple silicon or Intel.

> **Status:** version 0.6.0 is an early release. All planned features are in, and testing for v1.0 is under way, so expect some rough edges.

## FAQ

<details>
<summary><b>Is it really free?</b></summary>
<br>
Yes. There is no paid tier, trial, account or advertising. The code is licensed under GPL-3.0, so you can also read it, build it and change it.
</details>

<details>
<summary><b>Could it delete something I need?</b></summary>
<br>
You review everything first, and only items marked Safe are selected for you. Files go to the Trash by default, so you can restore them with Undo until you empty it. A few actions, such as emptying the Trash itself, are permanent.
</details>

<details>
<summary><b>Why does it ask for Full Disk Access?</b></summary>
<br>
macOS hides many caches, logs and app files from apps without it, so a scan would miss much of what can be cleaned. The app still works without it and tells you what is missing.
</details>

<details>
<summary><b>Why does macOS warn me the first time?</b></summary>
<br>
This build isn't notarized by Apple yet. You can allow it once in System Settings, or build the app yourself from the source code.
</details>

<details>
<summary><b>Is it an antivirus?</b></summary>
<br>
No. The Security Audit checks startup items, signatures and settings, and matches known adware against open rules. It works alongside the malware protection built into macOS.
</details>

<details>
<summary><b>Will it make my Mac faster?</b></summary>
<br>
It can free disk space and turn off startup items you don't need. We don't promise speed boosts, and tasks that are rarely useful are labelled that way in the app.
</details>

## Build from source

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

## Contributing

Bug reports, fixes and new cleanup rules are welcome. Adding a rule needs only a few lines of YAML and no Swift: see [CONTRIBUTING.md](CONTRIBUTING.md).

- [Feature specifications](docs/features/README.md) · [Build plan & architecture](docs/PLAN.md) · [Benchmarks](docs/BENCHMARKS.md)
- [Security policy](SECURITY.md) · [Code of conduct](CODE_OF_CONDUCT.md)

<div align="center">

### ⭐ If Mac Housekeeper helps you, [give it a star](https://github.com/SoftEntra/mac-housekeeper)

It helps other Mac users find a free, open alternative.

</div>

## License

[GPL-3.0](LICENSE). Mac Housekeeper is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License, version 3.
