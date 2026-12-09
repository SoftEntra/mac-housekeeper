# 02 · App Uninstaller & Leftovers

**Priority:** P0 · **Milestone:** v0.1 · **CleanMyMac equivalent:** Applications → Uninstaller, Leftovers, Unused, Installers

## User value
Dragging an app to the Trash leaves preferences, caches, containers, launch agents and helper tools spread across up to eight Library folders. This is the feature reviewers praise most.

## Functional requirements
1. **App list:** every app in `/Applications`, `~/Applications` and `/Applications/Utilities` (plus any extra folders the user configures). Show icon, name, version, size (bundle plus related files), source (App Store, Homebrew, Setapp, direct), last-opened date, and architecture (Apple Silicon, Intel, Universal).
2. Search, sort (name, size, last used), and filter by source.
3. **Uninstall:** selecting an app shows a tree of the bundle and every related file, grouped by kind (Preferences, Caches, Containers, Launch Agents, and so on), each with a checkbox. "Uninstall" quits the app (asking first), unloads its launch agents, and trashes everything selected.
4. **Reset app:** remove only the app's data and keep the app, which fixes misbehaving apps.
5. **Drag & drop:** dropping an `.app` onto the window or Dock icon opens the uninstall sheet (AppCleaner-style).
6. **Leftovers:** list orphaned files whose owning app no longer exists.
7. **Unused apps:** apps not opened for N days (default 90).
8. **Installers:** `.dmg` and `.pkg` files in Downloads and Desktop, with a note when the matching app is already installed.
9. **Homebrew-aware:** for cask-installed apps, offer `brew uninstall --cask --zap <cask>`.
10. **Optional sentinel (P2):** watch `/Applications` with FSEvents and offer to clean leftovers when an app is dragged to the Trash.

## How related files are found
Collect **identifiers** for the app: the bundle id (`CFBundleIdentifier`), the bundle name and executable name, the Team ID (from the code signature), the bundle ids of embedded helpers and extensions (`Contents/Library/LoginItems`, `Contents/PlugIns`, `Contents/XPCServices`), and any `SMPrivilegedExecutables` keys.

Then search these locations for names that **match an identifier** (exact match or `identifier.*` prefix; fuzzy name matches only as `review`):

```
~/Library/{Application Support, Caches, Preferences, Preferences/ByHost, Containers,
           Group Containers, Saved Application State, Logs, Cookies, HTTPStorages,
           WebKit, LaunchAgents, Application Scripts, Internet Plug-Ins, Services}
/Library/{Application Support, Caches, Preferences, LaunchAgents, LaunchDaemons,
          PrivilegedHelperTools, Logs, Extensions, Internet Plug-Ins, Audio/Plug-Ins}
/private/var/db/receipts/<bundleid>*.{bom,plist}  →  `pkgutil --pkgs` / `--files <pkg-id>` / `--forget`
```

Group Containers match on `<TeamID>.<bundleid-prefix>` or `group.<bundleid>`. Launch agent and daemon plists also match when their `Program` or `ProgramArguments` points into the app bundle.

**Leftovers** run the matching in reverse: collect the identifiers of every installed app (and Apple's `com.apple.*`), then list items in the locations above that match no installed app. Sort the results by confidence (strong for an exact bundle-id-shaped name, weak for anything else). Weak matches are `review` and never preselected.

## Technical approach
- **App discovery:** read `Info.plist` with `Bundle(url:)`, the icon with `NSWorkspace.icon(forFile:)`, and the size by walking the bundle for allocated size.
- **Source detection:** `Contents/_MASReceipt` means App Store; `brew list --cask` combined with the `Caskroom` metadata means Homebrew.
- **Last opened:** Spotlight `kMDItemLastUsedDate` (`MDItemCreateWithURL`), falling back to the bundle's access date.
- **Code signature / Team ID:** `SecStaticCodeCreateWithPath` → `SecCodeCopySigningInformation` (`kSecCodeInfoTeamIdentifier`).
- **Quit:** `NSRunningApplication.terminate()`, then `forceTerminate()` after a timeout with the user's confirmation.
- **Launch agents and daemons:** `launchctl bootout gui/<uid>/<label>` for user agents, and the helper for system daemons, before trashing their plists.
- **Deletion:** `NSWorkspace.shared.recycle` for the app bundle (App Management permission). Root-owned bundles and `/Library` items go through the helper.
- **Apple apps:** system apps (`/System/Applications`) are never listed. Apple apps in `/Applications` (Pages, GarageBand) can be removed, with a warning.

## Edge cases
- App is running from a mounted DMG: refuse, and suggest ejecting the image.
- Shared vendor folders (for example `~/Library/Application Support/Adobe`) are used by several apps. Never preselect them while another app from the same vendor or Team ID is installed.
- Several copies or versions of the same app: only remove data when it is the last copy.
- Setapp and other app managers: warn that their manager may reinstall the app.
- Apps with kernel or system extensions: list them and explain that removal needs a reboot or approval in System Settings (`systemextensionsctl`).

## Acceptance criteria
- [ ] Fixture tests with 10 real-world app layouts (Electron app, sandboxed MAS app, app with privileged helper, Adobe-style vendor folder, Homebrew cask).
- [ ] No false positives on Apple system data in the fixture suite.
- [ ] Uninstall of a running app prompts and succeeds after quit.
- [ ] Undo restores the app and all related files.
- [ ] `cleaner uninstall <App> --dry-run` lists the same files as the UI.
