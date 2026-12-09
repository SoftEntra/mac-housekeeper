# CleanMyMac: Feature Research & Popularity Analysis

_Researched 2026-12-09. Sources are listed at the bottom. Usage numbers come from the vendor's own marketing, so treat them as directional, not audited._

## 1. What CleanMyMac is today

CleanMyMac (by MacPaw, version 5.7.5 as of 2026-12-01) is a paid macOS utility ("starting at $3.33/month", 7-day trial). It claims 29M downloads and "25+ tools". The website groups the tools into five modules, plus **Smart Care**, a one-click scan that it recommends as the starting point.

## 2. Full feature inventory

| Module | Feature | What it does |
|---|---|---|
| **Smart Care** | One-click scan | Runs 5 core tasks (cleanup, protection, performance, apps, clutter) and fixes what is safe to fix |
| **Cleanup** | System Junk | Caches, logs, leftovers, "20+ types of junk", language files, extra binaries, old document versions |
| | Trash bins | Empties every Trash (user and external drives) |
| | Large & Old Files | Lists the biggest and least-recently-used files |
| | Duplicates | Finds byte-identical files |
| | Similar Images | Groups photos that look nearly the same (bursts, re-edits) |
| | Space Lens | Interactive storage map of the drive, folders sorted by size |
| **Performance** | Background & Login Items | Lists launch agents, daemons and login items and lets you disable them |
| | Maintenance | "Under-the-hood maintenance": flush DNS, reindex Spotlight, free RAM, rebuild Launch Services, thin Time Machine snapshots, and similar |
| | Menu bar app | Memory pressure, CPU, storage, network, top resource consumers, "free up memory" |
| | Connected devices | Battery and status of Bluetooth/USB devices |
| | Speed test | Internet speed test |
| | My Activity / Health | History of space freed, threats removed, health status |
| **Applications** | Uninstaller | Removes the app and every related file |
| | App Leftovers | Finds files of apps that are already deleted |
| | Unused apps | Flags apps not opened in a long time |
| | Installers | Finds leftover `.dmg` / `.pkg` installers |
| | App Updater | Finds outdated apps and updates them in batches |
| **Protection** | Malware Removal | Quick, Normal or Deep scan for adware, spyware and cryptominers, including persistence items |
| | Real-time monitor | Watches Downloads and launch items for threats |
| | Privacy | Browser history, cookies and caches, recent items, saved Wi-Fi networks |
| | App Permissions | Reviews camera, mic, Full Disk Access and other permissions per app |
| **Cloud Cleanup** | iCloud / Google Drive / OneDrive / Dropbox | Finds large cloud files and removes local copies while keeping them in the cloud |
| | Email unsubscribe | Finds promo senders and unsubscribes (requires mailbox access) |

From the previous generation (CleanMyMac X), still widely referenced: **Shredder** (secure delete), **Extensions manager** (Safari extensions, Spotlight/QuickLook plugins, preference panes), **Mail attachments**, **iOS backups / iTunes junk**, **Photo junk**.

## 3. Popularity ranking

There is no public telemetry, so the ranking combines three signals:

1. **Vendor usage numbers** (monthly, self-reported): junk cleaned 35M GB (avg. 9 GB per user); 8.6M clutter items; 362K app-uninstall cleanups and 165 TB of leftovers; 168K performance users; 139K protection cleanups; "1B+ privacy items".
2. **Independent reviews** (TechRadar, Macworld, EaseUS, Capterra, MacRumors forum): the Uninstaller and leftovers removal get the most praise, followed by the disk visualizer and Smart Scan or Care. Reviewers rate malware detection and the "speed-up" claims as weak.
3. **Where open-source demand already exists**: the most-starred free alternatives are uninstallers (Pearcleaner, AppCleaner), disk visualizers (GrandPerspective, DaisyDisk-style tools), duplicate finders (dupeGuru) and system monitors (Stats). People clearly want these functions without a subscription.

| Rank | Feature | Evidence | Our priority |
|---|---|---|---|
| 1 | **System Junk cleanup** | Largest volume (35M GB/month), core of Smart Care | **P0** |
| 2 | **App Uninstaller + Leftovers** | 362K/month, most praised by reviewers, strong OSS demand | **P0** |
| 3 | **Space Lens (disk visualizer)** | Praised by TechRadar and Macworld; GrandPerspective and DaisyDisk demand | **P0** |
| 4 | **Large & Old Files** | Part of "clutter" (8.6M items/month), cheap to build on top of the disk scanner | **P0** |
| 5 | **Smart Care (one-click)** | The vendor's recommended entry point; EaseUS names it a best feature | **P1** |
| 6 | **Duplicates & Similar Photos** | Part of clutter; dupeGuru demand | **P1** |
| 7 | **Privacy cleanup** | "1B+ items/month" (counts every cookie) | **P1** |
| 8 | **Login & Background Items** | 168K performance users/month; real, measurable effect | **P1** |
| 9 | **Maintenance tasks** | Bundled with performance | **P1** |
| 10 | **Menu bar monitor** | Stats (OSS) is very popular | **P2** |
| 11 | **App Updater** | Useful; "Latest" (OSS) proves demand | **P2** |
| 12 | **Security audit (malware)** | 139K/month, but reviewers call detection weak; an OSS project cannot match a commercial AV engine | **P2**, framed as an *audit* |
| 13 | **Cloud cleanup (evict local copies)** | Newer feature, niche | **P3** |
| 14 | **Extensions manager** | Niche, power users | **P3** |
| 15 | **Speed test, connected devices** | Nice-to-have, trivial on top of built-in tools | **P3** |
| — | Email unsubscribe | Needs mailbox credentials; privacy risk; off-mission | **Out of scope** |
| — | Language files & binary thinning | **Breaks app code signatures** on modern macOS, and App Management protection blocks it | **Will not build** |
| — | Shredder | Secure overwrite is ineffective on SSD/APFS (copy-on-write, wear leveling). FileVault is the real answer | **Will not build** (offer a "force delete" instead) |
| — | "Free up RAM" as a speed-up | `purge` gives no lasting benefit on modern macOS | Available only as a maintenance task with an honest description |

## 4. Gaps we can turn into advantages

Reviews and user complaints point to things a free, open-source tool can do better:

- **Trust.** Users hesitate to give Full Disk Access to closed-source cleaners. We will be open source, send **zero telemetry**, and keep every cleaning rule in a human-readable file.
- **Safety.** Everything goes to the Trash by default and keeps an undo journal, every view has a dry-run preview, and nothing is ever deleted silently.
- **Scheduling.** A common complaint is that there are no automated weekly cleanups. We will add scheduled scans that send notifications.
- **Developer junk.** Xcode DerivedData, simulators, Docker, and the node/pip/brew/cargo/gradle caches often add up to tens of GB, and CleanMyMac barely covers them. Mole (OSS) shows that people want this.
- **CLI.** A `cleaner` command-line tool for power users, scripts and CI.
- **Honesty.** We do not overclaim "speed boosts" or "99% malware detection".
- **Price.** It is free.

## 5. Open-source prior art (study it; check licenses before reusing any code)

| Project | Area |
|---|---|
| Pearcleaner | App uninstaller, leftovers |
| AppCleaner (freeware, not OSS) | Uninstaller UX reference |
| GrandPerspective, Disk Inventory X | Disk visualization (treemap) |
| dupeGuru | Duplicate detection |
| Stats (exelban) | Menu bar system monitor |
| Latest (mangerlahn) | App update checking (Sparkle and MAS) |
| KnockKnock, BlockBlock (Objective-See) | Persistence and security auditing |
| BleachBit (CleanerML) | Community-maintained declarative cleaning rules |
| Mole, PureMac | CLI and lightweight cleaners, developer junk |

## Sources

- https://cleanmymac.com/ and feature pages (`/mac-cleaner`, `/mac-optimizer`, `/mac-app-uninstaller`, `/mac-malware-removal`, `/mac-cloud-cleanup`)
- [TechRadar review](https://www.techradar.com/reviews/cleanmymac-x-for-mac-review)
- [Macworld review](https://www.macworld.com/article/352922/cleanmymac-x-review-macos.html) and [best Mac cleaner comparison](https://www.macworld.com/article/673271/best-mac-cleaner-tested-compared.html)
- [EaseUS review](https://www.easeus.com/mac-cleanup/cleanmymac-review.html)
- [Capterra reviews](https://www.capterra.com/p/232745/CleanMyMac-X/reviews/)
- [Software Advice reviews](https://www.softwareadvice.com/ca/cmms/cleanmymac-x-profile/reviews/)
- [MacRumors forum thread](https://forums.macrumors.com/threads/cleanmymac-x-worth-it.2368416)
- [Setapp: AppCleaner alternatives](https://setapp.com/app-reviews/best-appcleaner-alternative-for-mac)
- [OpenAlternative: CleanMyMac](https://openalternative.co/alternatives/cleanmymac)
- [AlternativeTo: CleanMyMac](https://alternativeto.net/software/cleanmymac/)
