# 11 · Security Audit

**Priority:** P2 · **Milestone:** v0.4 · **CleanMyMac equivalent:** Protection → Malware Removal, Real-time Monitor

## Honest positioning
An open-source project can't ship a commercial-grade antivirus signature engine, and reviewers already rate CleanMyMac's detection as weak. Instead we build a transparent **security audit**: it finds the places where Mac malware and adware actually persist, checks code signatures, and flags known-bad items from open rule sets. The UI never claims a detection percentage.

## Functional requirements
1. **Scan levels:**
   - **Quick:** persistence locations only.
   - **Normal:** adds Applications, Downloads and browser extensions.
   - **Deep:** adds the whole home folder plus `/Library` and `/Users/Shared`.
2. **Checks:**
   - **Persistence inventory** (KnockKnock-style): launch agents and daemons, login items, BTM entries, cron jobs (`crontab -l`), `/etc/periodic`, shell profile injections (`.zshrc`, `.zprofile`, `.bash_profile` lines that download or eval remote content), authorization plugins, kernel and system extensions, configuration profiles (`profiles list`), DNS settings, and browser homepage and search hijacks.
   - **Code signature status** for every persistent executable and app: Apple, notarized Developer ID, ad-hoc, unsigned, or invalid. Unsigned or ad-hoc persistent items are highlighted.
   - **Known-bad rules:** YARA rules (via the `libyara` C library) from an openly licensed rule set; IOC lists of bundle ids, Team IDs and file hashes kept in `Rules/security/`.
   - **Browser extensions:** list them for Safari (`pluginkit -mAvvv -p com.apple.Safari.web-extension`), Chromium (`<Profile>/Extensions/*/manifest.json`) and Firefox (`extensions.json`), and flag extensions with broad permissions or known-bad IDs.
   - **System posture:** SIP (`csrutil status`), Gatekeeper (`spctl --status`), FileVault (`fdesetup status`), firewall, automatic security updates, and the XProtect version.
3. **Remediation:**
   - Disable or remove persistence items (with undo).
   - Quarantine files to an app-managed folder with permissions `0700` (not deletion).
   - Remove malicious profiles by opening System Settings.
4. **Real-time watch (lightweight):** an FSEvents watcher on `~/Downloads` and the LaunchAgents/LaunchDaemons folders. It notifies on new persistence items or on downloads that match rules (BlockBlock-style, notify-only). Full Endpoint Security blocking needs Apple's restricted entitlement and is a future research item.

## Technical approach
- **Signatures:** `SecStaticCodeCreateWithPath` + `SecStaticCodeCheckValidityWithErrors` (`kSecCSCheckAllArchitectures`), and `SecCodeCopySigningInformation` for the Team ID. Notarization is checked with `SecRequirementCreateWithString("notarized")` on Developer ID code.
- **Quarantine:** read the `com.apple.quarantine` xattr to show where a file came from.
- **Hashing:** CryptoKit SHA-256.
- Rule updates come from the project's GitHub repo (signed release assets). Downloading them is opt-in and auditable.

## Acceptance criteria
- [ ] Detects all items in a test VM seeded with known adware persistence samples, or with harmless test equivalents that mimic their persistence.
- [ ] No false "threat" labels on a clean macOS install (only informational findings).
- [ ] Remediation is reversible through quarantine.
