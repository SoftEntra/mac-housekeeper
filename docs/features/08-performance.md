# 08 · Performance: Login & Background Items, Maintenance

**Priority:** P1 · **Milestone:** v0.2 · **CleanMyMac equivalent:** Performance → Login Items, Background Items, Maintenance

## User value
Users see and control everything that starts automatically, which is the most common real cause of slow boots and background CPU use. They also get honest one-click maintenance tasks for common fixes (DNS, Spotlight, "Open With" menu duplicates).

## A. Login & background items

### Functional requirements
1. One unified list of everything that runs automatically:
   - **Login items:** both modern (`SMAppService`) and legacy (shared file list).
   - **Launch agents:** `~/Library/LaunchAgents` and `/Library/LaunchAgents`.
   - **Launch daemons:** `/Library/LaunchDaemons`.
   - **Privileged helpers:** `/Library/PrivilegedHelperTools`.
   - **App-embedded background items:** from the Background Task Management database.
2. Per item, show the owning app (resolved via `Program`/`BundleProgram` path → bundle), the signer (Team ID or Apple, unsigned highlighted), whether it is loaded or running, its current CPU and memory if running, and when it was added.
3. Actions: **Disable** (reversible), **Enable**, **Remove** (trash the plist after `bootout`), Reveal in Finder.
4. Flag **orphans**: items whose program no longer exists, which are usually leftovers.
5. Show suggestions such as "12 items start at login; 3 belong to apps you haven't used in 6 months".

### Technical approach
- **Agents and daemons:** parse the plists (`PropertyListSerialization`). Read the loaded state from `launchctl print gui/<uid>/<label>` and `system/<label>`. Disable with `launchctl disable gui/<uid>/<label>` plus `bootout`; system domains go through the helper.
- **Background Task Management** (macOS 13+): `sfltool dumpbtm` (needs root, through the helper) provides the authoritative list that System Settings shows. Parse it defensively because the format is not stable. When it isn't available, fall back to the plist scan.
- **Modern login items** of other apps can't be toggled through a public API. Deep-link to `x-apple.systempreferences:com.apple.LoginItems-Settings.extension`.
- **Legacy login items:** list and remove them through `System Events` AppleScript (`login items`). This needs the Automation permission and is requested only on use.
- Per-process CPU and memory come from `proc_pid_rusage` and `proc_listallpids`.

## B. Maintenance tasks

| Task | Command | Root | Honest description shown to user |
|---|---|---|---|
| Flush DNS cache | `dscacheutil -flushcache` + `killall -HUP mDNSResponder` | yes | Fixes websites not loading after network or DNS changes |
| Reindex Spotlight | `mdutil -E /` | yes | Fixes missing search results. Re-indexing takes a while and uses CPU |
| Rebuild Launch Services | `lsregister -kill -r -domain local -domain system -domain user` | no | Fixes duplicate entries in "Open With" menus |
| Thin Time Machine local snapshots | `tmutil thinlocalsnapshots / 999999999999 4` | no | Frees purgeable space now instead of waiting for macOS |
| Free up RAM | `purge` | yes | Clears the disk cache. **Rarely needed**, because macOS manages memory well |
| Verify startup disk | `diskutil verifyVolume /` | no | Read-only health check; shows any errors it finds |
| Clear font caches | `atsutil databases -removeUser` | no | Fixes garbled or duplicate fonts (log out to apply) |
| Run periodic scripts | `periodic daily weekly monthly` (only if present on this macOS) | yes | Legacy log rotation |

- Each task is a **rule of type `command`** with `requiresRoot`, `availableOn` (a macOS version range) and `lastRun` tracking. Tasks are suggested in Smart Care when `lastRun` is older than a threshold.
- Root tasks run through the privileged helper, which only accepts **task ids** from a fixed allowlist, never arbitrary commands.

## Acceptance criteria
- [ ] The item list matches System Settings → Login Items & Extensions on test machines.
- [ ] Disable/enable is reversible and survives a reboot.
- [ ] The helper rejects any command not on its allowlist (unit and XPC tests).
- [ ] Maintenance tasks show their output and exit status.
