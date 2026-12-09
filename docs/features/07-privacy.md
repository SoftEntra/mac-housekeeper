# 07 · Privacy Cleanup & App Permissions

**Priority:** P1 · **Milestone:** v0.2 · **CleanMyMac equivalent:** Protection → Privacy, Application Permissions

## User value
Lets users wipe their browsing traces per browser and see, in one place, which apps can use the camera, microphone, screen recording, Full Disk Access and other sensitive permissions.

## A. Privacy cleanup

### Functional requirements
1. Detect installed browsers: Safari, Chrome, Edge, Brave, Arc, Vivaldi, Opera (all Chromium) and Firefox. List each of their **profiles** separately.
2. Per browser and profile, list the categories with item counts: **History, Cookies, Cache, Download history, Autofill form data, Local storage / IndexedDB, Session (open tabs)**. Saved passwords are listed but never preselected, and are shown with a strong warning.
3. A browser must be closed before its data can be cleaned. Offer "Quit browser and clean".
4. System traces:
   - **Recent items:** Finder recents, per-app recent documents, recent servers.
   - **Quick Look thumbnail cache.**
   - **Terminal history:** `~/.zsh_history`, `~/.bash_history` (expert, unselected).
   - **Saved Wi-Fi networks:** list them and remove selected ones (admin).
5. Cookie allowlist: keep logins for chosen domains.

### Technical approach
| Data | Location | Method |
|---|---|---|
| Safari history | `~/Library/Safari/History.db` | SQLite (`DELETE FROM history_items` + `history_visits`) — **needs Full Disk Access**, Safari closed |
| Safari cookies/cache | `~/Library/Containers/com.apple.Safari/Data/Library/Cookies/`, `~/Library/Caches/com.apple.Safari` | file removal |
| Chromium family | `~/Library/Application Support/<Vendor>/<Browser>/<Profile>/{History, Cookies, Web Data, Local Storage, IndexedDB, Sessions}`; cache in `~/Library/Caches/<Vendor>/<Browser>/<Profile>` | SQLite (`urls`, `visits`, `downloads` tables) or file removal |
| Firefox | `~/Library/Application Support/Firefox/Profiles/*/{places.sqlite, cookies.sqlite, formhistory.sqlite}`; cache in `~/Library/Caches/Firefox/Profiles/*` | SQLite |
| Recent items | `~/Library/Application Support/com.apple.sharedfilelist/*.sfl3` (and `.sfl2`) | Remove the file and restart `sharedfilelistd` (it regenerates) |
| QuickLook cache | `qlmanage -r cache` | command |
| Wi-Fi | `networksetup -listpreferredwirelessnetworks <if>` / `-removepreferredwirelessnetwork <if> <ssid>` | helper (admin) |

- Browser data paths are **rules** (see [S3](README.md#s3-rule-driven-cleaning)), so the community can add new browsers.
- SQLite edits run through a small wrapper (system `libsqlite3`) inside a transaction, after backing up the database to the undo journal.

## B. App Permissions review

### Functional requirements
1. Show a matrix of apps × permissions: Camera, Microphone, Screen Recording, Accessibility, Full Disk Access, Input Monitoring, Location, Contacts, Calendars, Photos, Automation, and Files & Folders.
2. Filter by "apps I haven't used in 90 days that still have access".
3. Actions: **Reset** a permission for an app (`tccutil reset <Service> <bundle-id>`), or **Open the matching System Settings pane** with a deep link.

### Technical approach
- Reading TCC: the user database `~/Library/Application Support/com.apple.TCC/TCC.db` and the system database `/Library/Application Support/com.apple.TCC/TCC.db` are SQLite (`access` table: `service`, `client`, `auth_value`). Reading them **needs Full Disk Access**. They are **read-only** to us: SIP prevents writes, and we never attempt them.
- The schema differs across macOS versions, so the reader checks the columns at runtime and degrades gracefully.
- Location permissions are not in TCC (`locationd`) and are shown as "open System Settings".

## Acceptance criteria
- [ ] Cleaning Chrome history leaves bookmarks and passwords intact (fixture DBs).
- [ ] Refuses to touch a browser profile while the browser runs.
- [ ] Permissions screen works (with a degraded view) without Full Disk Access.
- [ ] Never writes to TCC.db.
