# Build Plan

_Name: **Cleaner** · License: **GPL-3.0** · Minimum macOS: **14**. Status (2026-12-09): Phases 0–4 implemented; first testing pass done (57 tests); manual QA matrix and v1.0 hardening next._

## 1. Vision & principles

A **free, open-source, privacy-first Mac maintenance app** that covers the CleanMyMac features people actually use (see the [research](research/cleanmymac-analysis.md)) and wins on trust:

1. **Safe by default:** scan → review → Trash, with an undo journal. Nothing is deleted silently ([S1](features/README.md#s1-safety-model-non-negotiable)).
2. **Transparent:** every cleanup target is a readable rule file, and every command run is shown and logged.
3. **Private:** no telemetry and no account. Network access happens only for opt-in features (app updates, rule updates) and lists the hosts it contacts.
4. **Honest:** no fake "speed boost" or "99% detection" claims.
5. **For everyone:** a simple one-click Smart Care for most users, detailed modules plus a CLI for power users and developers.

## 2. Tech stack

| Concern | Choice | Why |
|---|---|---|
| Language | **Swift 6** (strict concurrency) | Native APIs (IOKit, Security, Vision, PhotoKit) and performance |
| UI | **SwiftUI** (AppKit where needed: `NSWorkspace`, drag & drop, Quick Look) | Modern, accessible, less code |
| Minimum OS | **macOS 14 Sonoma** | `@Observable`, mature `SMAppService`, `MenuBarExtra`; covers the vast majority of active Macs |
| Architecture | Apple Silicon + Intel (universal) | Inclusive |
| Packaging | Swift Package Manager for all logic; **XcodeGen** `project.yml` for the app targets | Merge-friendly, no `.pbxproj` conflicts for contributors |
| CLI | `swift-argument-parser` | Standard |
| Rules | YAML via `Yams`, validated by a JSON Schema in CI | Contributor-friendly |
| Storage | JSON files in Application Support (settings, history, undo journal) | Simple, local, no dependency |
| Updates (self) | **Sparkle 2** (EdDSA-signed appcast on GitHub Releases) | De-facto standard outside the MAS |
| Security rules | YAML IOC lists (bundle ids, Team IDs, launch labels, paths, SHA-256, shell patterns) | No C dependency; YARA can be added later |
| Lint/format | SwiftLint + swift-format | Consistency |

**Distribution:** the app needs Full Disk Access and deletes files across the system, so it **cannot be sandboxed** and won't ship on the Mac App Store. It ships as a Developer ID-signed, **notarized** DMG on GitHub Releases plus a **Homebrew cask**. Signing needs an Apple Developer account ($99/yr). Contributors can build unsigned locally.

## 3. Architecture

```
┌───────────────────────────── Cleaner.app (SwiftUI) ─────────────────────────────┐
│  Sidebar modules · Smart Care · Space Lens · Uninstaller · … · MenuBarExtra     │
│                       ViewModels (@Observable, @MainActor)                       │
└───────────────┬──────────────────────────────────────────────┬──────────────────┘
                │ async/await                                  │ XPC (validated)
┌───────────────▼──────────────── CleanerKit (SwiftPM) ───────┐ ┌▼──────────────────────┐
│ Core: FileItem, Rule, RuleEngine, SafetyGuard (denylist),   │ │ CleanerHelper         │
│       CleanupExecutor (trash/delete/command), Journal/Undo, │ │ (SMAppService.daemon) │
│       Scanner protocol, HealthCheck protocol, Permissions   │ │ root-only operations: │
│ Modules: Junk · Apps · DiskAnalyzer · Duplicates · Photos · │ │ allowlisted task ids, │
│   Privacy · Performance · Monitor · Updater · Security ·    │ │ path-validated delete │
│   Cloud · Extensions                                        │ └───────────────────────┘
└───────────────▲─────────────────────────────▲───────────────┘
                │                             │
       ┌────────┴────────┐          ┌─────────┴──────────┐
       │ cleaner (CLI)   │          │ CleanerAgent       │
       │ same engine,    │          │ (login item:       │
       │ --dry-run/--json│          │ schedules, alerts) │
       └─────────────────┘          └────────────────────┘
```

- **CleanerKit** contains all logic and has **no UI dependency**. It is fully unit-testable against fake file trees, through a `FileSystem` protocol with real and in-memory implementations.
- Each feature module exposes a `Scanner` (produces results) and optional `HealthCheck` (for Smart Care). The UI and CLI are thin layers over it.
- **Rules** live in `Sources/CleanerKit/Rules/` (SwiftPM resources must sit inside the target) and are bundled into the app and CLI. Users can add or override rules in `~/Library/Application Support/Cleaner/Rules/`.

### Privileged helper
- Installed with `SMAppService.daemon(plistName:)`. The user approves it once in System Settings.
- The XPC connection checks the client's code signature (`setCodeSigningRequirement`, same Team ID) on macOS 13+.
- The API is **small and typed**: `removeItems(paths, ruleID)`, `runTask(taskID)`, `launchctl(action, label)`, `dumpBTM()`. The helper validates every path again against the rule's allowed prefixes and the protected-path denylist. It **never runs arbitrary shell strings**.
- It is optional: without it, root-only items are shown as "needs helper" and the rest of the app works.

## 4. Repository layout

```
cleaner/
├── README.md  LICENSE  CONTRIBUTING.md  CODE_OF_CONDUCT.md  SECURITY.md
├── project.yml                 # XcodeGen: app, agent, helper targets
├── Package.swift               # CleanerKit + CLI
├── Sources/
│   ├── CleanerKit/             # Core/, Junk/, Apps/, DiskAnalyzer/, Duplicates/, ...
│   ├── CleanerCLI/
│   └── CleanerHelperProtocol/  # shared XPC protocol
├── App/                        # SwiftUI app (Views/, ViewModels/, Resources/, Localizable.xcstrings)
├── Agent/                      # background login item
├── Helper/                     # privileged daemon
├── Rules/                      # junk/, browsers/, developer/, updaters/, security/ + schema.json
├── Tests/
│   ├── CleanerKitTests/
│   └── Fixtures/               # fake home dirs, app layouts, browser DBs
├── docs/                       # research, feature specs, this plan
└── .github/workflows/          # ci.yml, release.yml
```

## 5. Milestones

Durations assume 1–2 part-time maintainers and are indicative only.

### Phase 0: Foundation (≈2 weeks)
- [x] Repo, license, CONTRIBUTING, CODE_OF_CONDUCT, SECURITY.md, issue templates
- [x] `Package.swift` with CleanerKit + CLI; XcodeGen app shell with sidebar navigation
- [x] Core: `Rule` + YAML loading + JSON Schema, `RuleEngine`, `SafetyGuard`, `CleanupExecutor` (Trash), `Journal` + Undo
- [ ] `FileSystem` protocol with an in-memory implementation for tests (part of the testing phase)
- [x] Permissions service and Full Disk Access onboarding screen
- [x] CI: build package + app and validate rules on GitHub Actions
- [x] CI: unit tests (`swift test`)
- [x] CI: JSON-Schema validation of rules (`scripts/validate_rules.py`)
- [x] CI: SwiftLint (`swiftlint lint --strict`, config in `.swiftlint.yml`)

### Phase 1: v0.1 "Useful on day one" (≈4–5 weeks) · P0
- [x] [01 System Junk](features/01-system-junk.md): ≥ 40 rules including developer junk
- [x] [02 Uninstaller & Leftovers](features/02-app-uninstaller.md)
- [x] [03 Space Lens](features/03-space-lens.md)
- [x] [04 Large & Old Files](features/04-large-old-files.md)
- [x] CLI: `cleaner junk | uninstall | du | large` with `--dry-run --json`
- [ ] First public **pre-release** (unsigned or signed), to gather feedback on rules and safety

### Phase 2: v0.2 "One click" (≈4–5 weeks) · P1
- [x] Privileged helper (needed for system junk, maintenance and daemons)
- [x] [05 Smart Care](features/05-smart-care.md) + background agent + scheduled scans + notifications
- [x] [06 Duplicates & Similar Photos](features/06-duplicates-similar-photos.md)
- [x] [07 Privacy & App Permissions](features/07-privacy.md)
- [x] [08 Login Items & Maintenance](features/08-performance.md)

### Phase 3: v0.3 "Always there" (≈3–4 weeks) · P2
- [x] [09 Menu Bar Monitor](features/09-menu-bar-monitor.md) (with speed test and devices)
- [x] [10 App Updater](features/10-app-updater.md)
- [x] Sparkle self-update (enabled once `SUFeedURL` and `SUPublicEDKey` are set) and a signed/notarized release workflow
- [ ] Homebrew cask (after the first signed release)

### Phase 4: v0.4 "Complete" (≈4 weeks) · P2/P3
- [x] [11 Security Audit](features/11-security-audit.md)
- [x] [12 Cloud Cleanup](features/12-cloud-cleanup.md)
- [x] [13 Extensions Manager](features/13-extensions-manager.md)

### v1.0: Hardening
- [ ] External safety review of all rules and the helper; fuzz the path validation
- [ ] Localization (start: English plus community languages via String Catalogs)
- [x] Accessibility pass 1: VoiceOver labels on all icon-only buttons, toggle semantics on checkboxes, spoken status messages
- [x] Accessibility pass 2 (code audit): status colours meet 4.5:1 contrast in light and dark mode (system orange/green measured 1.8:1); keyboard access for Space Lens (Open-folder button and accessibility action, ⌘↑ for Enclosing Folder)
- [ ] Accessibility pass 3: hands-on VoiceOver and keyboard-only walkthrough of every screen (needs a person at the Mac)
- [ ] Docs site, screenshots, "how we keep your files safe" page

## 6. Quality & testing

- **Unit tests** for every rule, matcher and size calculation, run against in-memory and fixture file trees. Fixtures include sample app layouts, browser SQLite DBs and plist files.
- **Safety property tests:** generate random file trees and rules, then assert that nothing outside the targets or inside the protected paths is ever selected.
- **Snapshot tests** of scan results (JSON) to catch rule regressions.
- **Integration tests** of the helper's XPC validation (malicious inputs are rejected).
- **Performance tests** (XCTest `measure`) for the scanner and the duplicate hasher on generated trees.
- **Manual QA matrix:** the latest two macOS versions, Intel and Apple Silicon, with and without Full Disk Access.

## 7. Open-source project setup

- **License (to decide):** GPL-3.0 is recommended, because it keeps derivatives open and discourages closed "scareware cleaner" repackaging. Apache-2.0 is the alternative if wider reuse matters more.
- **Governance:** a maintainer approves rule changes. A rule PR template asks for evidence that the target is regenerable or safe, plus the app versions it was tested on.
- **Good first issues:** new junk rules, new browser paths, updater mappings, translations.
- **Security policy:** private disclosure via GitHub Security Advisories, which matters especially for the helper.
- **No telemetry, ever.** Crash reports are opt-in and user-initiated only (for example "Copy diagnostic info").

## 8. Risks & mitigations

| Risk | Mitigation |
|---|---|
| A rule deletes user data | Trash and undo by default, safety levels, protected denylist, rule review, fixture tests |
| macOS changes paths or formats (TCC, BTM, browsers) | Rules are data; defensive parsers; CI on the latest macOS; graceful degradation |
| Helper becomes an attack surface | Minimal typed API, code-signing requirement on the client, path revalidation, no shell, security review |
| Apple Developer account and notarization cost | Project sponsor (GitHub Sponsors / Open Collective); unsigned builds for contributors |
| Users distrust another "cleaner" | Open source, no telemetry, honest copy, reproducible builds as a stretch goal |
| Scope creep | Milestones driven by the priority table; P3 features only after v0.3 |

## 9. Implementation notes & decisions

These decisions were made during implementation, following platform best practice:

| Topic | Decision |
|---|---|
| Background agent | A small **login-item app** (`Contents/Library/LoginItems/CleanerAgent.app`, `SMAppService.loginItem`) instead of a bare launch agent, because posting user notifications requires an app bundle |
| Helper | `SMAppService.daemon` with `Contents/Library/LaunchDaemons/app.cleaner.Cleaner.Helper.plist`. The XPC listener requires clients to have the same Team ID and Cleaner's identifier. It also enforces a shared `HelperPathPolicy` allowlist and runs fixed task ids only |
| Disk scanner | `fts(3)`, parallel per top-level folder. Files under 1 MB are aggregated per folder to keep memory bounded. Hard links are counted once, dataless cloud files are skipped, and other volumes are not crossed |
| Large files | Spotlight `MDQuery` fast path, with a file-system walk as the fallback |
| Duplicates | SHA-256 (CryptoKit) staged hashing. Optional byte-by-byte verification before removal |
| Similar photos | Vision `VNGenerateImageFeaturePrintRequest` plus time-window clustering, with Core Image edge energy for sharpness |
| Privacy | Browser SQLite databases are backed up to the journal folder before rows are deleted. TCC is read-only |
| Updater | Off by default (opt-in). Sources: Sparkle appcasts, iTunes lookup API, `brew outdated --greedy`, GitHub releases map. MAS apps open the App Store |
| Security | YAML IOC rules seeded only with adware families documented in Apple's guidance. No detection-rate claims |
| Bundle id | `app.cleaner.Cleaner` (change in `project.yml` + `HelperConstants` before the first signed release) |

## 10. Testing phase — first pass (2026-12-09)

`swift test` runs 57 tests in 15 suites (Swift Testing): SafetyGuard and helper path policy, rule loading for every bundled rule,
RuleEngine filters plus a 25-seed property test ("never selects outside the target globs"), executor dry run, delete, Trash + Undo, open-file guard,
FileSizer vs `du`, the disk analyzer tree, cache and rescan, duplicates, version and appcast parsing, uninstaller matching, browser DB cleanup, parsers and cloud names.
Read-only CLI smoke tests ran against a real Mac, and the app launch was smoke-tested.

Bugs found and fixed:
- **Safety:** Foundation strips `/private` from paths, so `/private/var/db` was not protected and valid `/private/var/log` helper paths were rejected. Fixed with `HelperPathPolicy.canonical`
- **Crash:** Space Lens read `fts_name` (a C flexible array member) with `String(cString:)`, which traps at runtime. The name is now read from `fts_path`
- Rule `exclude` patterns ignored `{a,b}` braces
- Deleted legacy login items appeared as "missing value"
- Launch items whose program was gone were reported as "unsigned" instead of "broken". Homebrew services are now notices, not warnings
- Battery health was missing on Macs that nest capacity keys in `BatteryData`
- Cloud provider names were garbled for some File Provider folders

Performance benchmarks against the §S5 budgets: **done**, and all budgets are met (see [BENCHMARKS.md](BENCHMARKS.md)). This also found and fixed a full-disk double-counting bug.

## 10b. Testing phase — full QA pass with helper and Full Disk Access (2026-12-09)

Signed build, helper approved, Full Disk Access granted. Every CLI command ran against real data. Every app screen was driven
through the accessibility API (scan, results, actions) and checked in screenshots. Tests: 69 in 19 suites.

**Privileged helper (19 checks, all pass):**
- An ad-hoc signed client and a client with the wrong identifier are refused.
- It removes allowed files.
- A symlink as the last path component removes only the link, never its target.
- Parent-symlink escapes, `..` traversal, relative and out-of-allowlist paths are rejected.
- Unknown tasks are rejected. Flush DNS, purge and the background-task dump run.
- `launchctl` rejects bad actions, `com.apple.*` labels and injection.
- Wi-Fi rejects bad interfaces and empty SSIDs.
- The app reaches the helper end to end through Maintenance → Flush DNS.

**End to end:**
- Uninstall → Undo restores every item byte-for-byte. History now marks undone sessions.
- Login item disable/enable round-trips through launchd.
- The background agent registers, idles at 0% CPU and 24 MB, and unregisters cleanly.
- The speed test works.

Bugs found and fixed:
- **Cleanup stalled for minutes:** the open-file guard called `proc_listpidspath` once per item. Each call walks every process,
  so cleaning 1,465 junk items took 311 s. It now takes one `OpenFiles.Snapshot` per request, and the same scan takes 8.8 s.
- **Leftovers never removed:** the self-protection check used a bare string prefix, so it also protected every
  `~/Library/Application Support/Cleaner*` folder that belongs to other apps.
- **Similar Photos over-grouped:** single-linkage union-find chained merely similar images (123 different app screenshots in one
  group, 122 pre-selected). It is now complete-linkage, with a stricter default threshold (0.35, measured on real data) and three new tests.
- **Layout:**
  - The Space Lens start screen with many volumes overflowed the window and pushed the sidebar under the title bar. Intros now use `CenteredScroll`.
  - Sidebar rows showed through the disk-space bar.
- **VoiceOver:** Space Lens volume buttons and the sidebar disk bar were exposed only as unlabeled progress indicators.
- **Wrong values:**
  - RAM was shown in decimal units (16 GB read as 17.18 GB).
  - `updates --json` printed a banner on stdout, which made the output invalid JSON.
  - A cloud account name had double parentheses.
  - Never-opened apps could never count as "unused", because the scan itself updated their access date.
- **CLI and copy:**
  - `uninstall X.app` and system apps gave the wrong error.
  - `undo --list` printed nothing when there were no sessions.
  - Privacy reported "0 items" without explaining that Full Disk Access was missing.
  - Counts said "1 items" or "suggestion(s)", and Smart Care's summary dropped warnings past the third.
  - Permissions showed bundle ids instead of app names.
  - The search field in the Uninstaller was truncated.
  - A stray "·" appeared for apps without a version.
  - The helper status in Settings was cut off.
  - Maintenance output was cut mid-line, and "Run" was enabled with nothing selected.

Known limitations (not bugs):
- An update feed that cannot be reached (Downie's server during this run) is skipped silently, so the app is shown as up to date.
- Destructive runs on the user's real data (System Junk "Move to Trash", Privacy "Clean", installing updates) were not run.
  The shared executor and Undo path were verified with fixtures instead.

## 11. Immediate next steps

1. **VoiceOver walkthrough** by a person (pass 3), and a manual cleanup of real junk on a test account.
2. Report update checks that failed instead of skipping them silently.
3. Create the GitHub repository and set the final bundle id, Sparkle feed URL and EdDSA key.
4. First signed, notarized pre-release, then a Homebrew cask.
