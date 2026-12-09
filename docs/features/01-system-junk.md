# 01 · System Junk Cleanup

**Priority:** P0 · **Milestone:** v0.1 · **CleanMyMac equivalent:** Cleanup → System Junk, Trash Bins, Mail Attachments

## User value
Reclaims space taken by caches, logs and other regenerable files (CleanMyMac reports an average of 9 GB per user per month) without breaking apps or deleting user data.

## Functional requirements
1. Scan every enabled rule in parallel and group the results by **category → rule → items**, with the size at each level.
2. Pre-select only `safe` rules and let the user expand any rule to deselect individual items.
3. Show the total selected size live, then clean with one button. Items go to the Trash by default (see [S1](README.md#s1-safety-model-non-negotiable)).
4. Show a per-rule "Why is this safe?" text that comes from the rule's `description`.
5. Settings: an exclusion list (paths or rules), a minimum file age, and an "Include system files (needs admin)" toggle.
6. Remember the last scan result and how much space each run freed, for the history view.

## Targets (initial rule set)

| Category | Paths / commands | Safety | Notes |
|---|---|---|---|
| User caches | `~/Library/Caches/*` | safe | Skip caches of running apps; skip `com.apple.Safari` unless Safari is closed |
| System caches | `/Library/Caches/*` | review | Root via helper |
| User logs | `~/Library/Logs/*` | safe | |
| System logs | `/Library/Logs/*`, `/private/var/log/*.gz` (rotated only) | review | Root; never touch the live `system.log` or ASL/unified log stores |
| Crash reports | `~/Library/Logs/DiagnosticReports/*`, `/Library/Logs/DiagnosticReports/*` | safe | |
| Trash | `~/.Trash/*`, `/Volumes/*/.Trashes/<uid>/*` | review | Emptying is permanent, so it always needs a separate confirmation |
| Downloads: installers | `~/Downloads/*.{dmg,pkg,mpkg,iso}` older than 7 days | review | Shared with Uninstaller → Installers |
| Mail downloads | `~/Library/Containers/com.apple.mail/Data/Library/Mail Downloads/*` | safe | Needs Full Disk Access |
| iOS backups | `~/Library/Application Support/MobileSync/Backup/*` | expert | Show device name and date from `Info.plist`; never preselect |
| iOS/iPadOS firmware | `~/Library/iTunes/*Software Updates/*.ipsw` | safe | |
| Broken preferences | `~/Library/Preferences/*.plist` that fail `PropertyListSerialization` | review | |
| Saved app state | `~/Library/Saved Application State/*` | review | Excludes running apps |
| Time Machine local snapshots | `tmutil listlocalsnapshots /` → `tmutil thinlocalsnapshots / <bytes> 4` | review | Reported as "purgeable" |
| **Developer: Xcode** | `~/Library/Developer/Xcode/DerivedData/*`, `Archives/*` (expert), `iOS DeviceSupport/*` (older than the latest 2 versions), `~/Library/Developer/CoreSimulator/Caches/*`, `xcrun simctl delete unavailable` | safe / expert | |
| **Developer: package managers** | Homebrew `brew cleanup -s`; npm `~/.npm/_cacache`; Yarn `~/Library/Caches/Yarn`; pnpm `~/Library/pnpm/store` (via `pnpm store prune`); pip `~/Library/Caches/pip`; CocoaPods `~/Library/Caches/CocoaPods`; Gradle `~/.gradle/caches`; Go `~/Library/Caches/go-build`; Cargo `~/.cargo/registry/cache` | safe | Prefer each tool's own prune command when it is installed |
| **Developer: Docker** | `docker system prune` (and `--volumes` as expert) | review | Only when the Docker daemon is running |
| **Developer: stale `node_modules`** | `node_modules` folders in projects not modified for 90+ days under user-chosen roots | review | Opt-in, and the user picks the root folders |

## Technical approach
- **Core types** (in `CleanerKit`): `Rule` (decoded from YAML), `RuleEngine` (expands globs, applies `exclude` and `minAgeDays`), `ScanResult` (rule → `[FileItem]`), and `CleanupExecutor` (trash, delete or command, writing every action to the journal).
- **Enumeration:** use `FileManager.enumerator(at:includingPropertiesForKeys:)` with `.totalFileAllocatedSizeKey`, `.contentModificationDateKey` and `.isSymbolicLinkKey`. Never follow symlinks. Scan rules concurrently with a `TaskGroup` capped at the number of CPU cores.
- **Sizes:** sum the *allocated* size, and count hard links once (track `(dev, inode)`).
- **Root rules:** the executor sends them to the privileged helper as `cleanPaths([String])`. The helper validates every path against the rule's allowed prefixes and the protected-path denylist again, because it must never trust the client.
- **Commands:** run them through `Process` with an argument array (no shell) and a timeout, and capture their output for the log.

## Edge cases
- Some apps (Slack, Spotify, browsers) rebuild huge caches right away. Show "regenerates" hints, and don't count those apps as "junk" in Smart Care more than once a week.
- Some files can't be moved to the Trash (for example on network volumes). Fall back to asking whether to delete them permanently.
- Files on external volumes need the user's confirmation per volume.
- Caches in sandboxed containers (`~/Library/Containers/*/Data/Library/Caches`): include them, and match running apps by container bundle id.

## Acceptance criteria
- [ ] Rule YAML validated against a JSON Schema in CI; ≥ 40 rules shipped.
- [ ] Scanning a fixture home directory produces deterministic results (snapshot tests).
- [ ] No item outside the rule's target globs can ever be selected (property test).
- [ ] Undo restores every trashed item to its original path.
- [ ] `cleaner junk --dry-run --json` prints the same results as the UI.
