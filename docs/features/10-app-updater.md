# 10 · App Updater

**Priority:** P2 · **Milestone:** v0.3 · **CleanMyMac equivalent:** Applications → Updater

## User value
One list of every outdated app, whatever its source, so users can keep their apps (and their security fixes) up to date without opening each app.

## Functional requirements
1. Check every installed app ([02](02-app-uninstaller.md) inventory) against its update source and list the outdated apps with the current version, available version, release notes and download size.
2. **Update** one app or **Update all**:
   - **Sparkle apps:** download, verify and install, or fall back to "Open app to update".
   - **App Store apps:** open the App Store updates page (`macappstore://showUpdatesPage`). There is no public API for installing MAS updates.
   - **Homebrew casks:** `brew upgrade --cask <name>` with live output.
   - Apps without a known source are marked "Unknown source"; the community can map them through a rules file.
3. Ignore a specific version, or ignore an app entirely.
4. **Privacy:** update checks contact third-party servers, so the feature is **off until the user enables it**, and the UI lists exactly which hosts are contacted.

## Technical approach
| Source | Detection | Version lookup |
|---|---|---|
| Sparkle | `SUFeedURL` in `Info.plist` (or a Sparkle framework present with a feed in user defaults) | Fetch and parse the appcast RSS (`<enclosure sparkle:version sparkle:shortVersionString>`), pick the newest item that matches `sparkle:minimumSystemVersion` |
| Mac App Store | `Contents/_MASReceipt/receipt` exists | `https://itunes.apple.com/lookup?bundleId=<id>&entity=desktopSoftware` → `version` |
| Homebrew cask | `brew list --cask --versions` + `brew outdated --cask --greedy --json=v2` | Homebrew CLI |
| Community map | `Rules/updaters/*.yaml` (bundle id → GitHub releases repo / JSON endpoint) | GitHub Releases API (unauthenticated, rate-limit aware) |

- **Version comparison:** compare `CFBundleShortVersionString` first and `CFBundleVersion` second, using semantic or numeric-segment comparison with tolerant parsing.
- **Sparkle install path:** download the enclosure, then verify the **EdDSA signature** (`sparkle:edSignature` against `SUPublicEDKey` from the installed app). The new bundle's code signature must be valid and have the **same Team ID** as the installed app. Quit the app, trash the old bundle (for undo), copy the new one in, and relaunch. If any check fails, fall back to "Open app to update".
- Prior art to study: the **Latest** open-source app.

## Acceptance criteria
- [ ] The app never installs an update whose signature or Team ID check fails (tests use tampered fixtures).
- [ ] Network access only happens after opt-in.
- [ ] Correctly detects the source for a fixture set of Sparkle, MAS and Homebrew apps.
