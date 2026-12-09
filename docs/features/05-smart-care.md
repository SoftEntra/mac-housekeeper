# 05 · Smart Care: One-Click Scan

**Priority:** P1 · **Milestone:** v0.2 · **CleanMyMac equivalent:** Smart Care

## User value
Non-technical users press one button and get a safe cleanup plus a short list of recommendations, with no need to understand modules.

## Functional requirements
1. One "Scan" button runs these modules in parallel, each with its own progress:
   - **Cleanup:** `safe` junk rules only ([01](01-system-junk.md)).
   - **Protection:** a quick security audit ([11](11-security-audit.md)) once that feature exists; until then, the privacy summary.
   - **Performance:** login and background item count, and maintenance tasks that are due ([08](08-performance.md)).
   - **Applications:** available app updates ([10](10-app-updater.md)), plus unused apps and leftovers.
   - **Clutter:** a summary of large files and duplicates in Downloads.
2. The result screen shows one card per module, with a headline ("4.2 GB of junk"), what will happen, and a "Review" link into the module.
3. "Run" applies only the **automatically safe** actions: trashing `safe` junk and running due maintenance that needs no admin rights. Everything else stays a recommendation that needs explicit review.
4. **Scheduled Smart Care:** daily, weekly or monthly. It scans in the background and sends a notification ("7.8 GB can be freed"). By default it never cleans automatically; an opt-in setting allows auto-cleaning of `safe` rules.
5. History: a timeline of past runs with the space freed and the issues found.

## Technical approach
- Every module implements a common protocol in `CleanerKit`:
  ```swift
  protocol HealthCheck: Sendable {
      var id: String { get }
      func scan(progress: ProgressReporter) async throws -> CheckResult  // summary + items + recommended actions
      func applySafeActions(_ result: CheckResult) async throws -> ActionReport
  }
  ```
- `SmartCareCoordinator` runs the checks in a `TaskGroup` with per-check timeouts, so one failing check doesn't fail the whole scan.
- **Scheduling:** a bundled login-item agent (`SMAppService.agent`) runs the scan headlessly through the same `CleanerKit`, then posts a `UNUserNotification`. Its schedule comes from `NSBackgroundActivityScheduler`, which respects battery and thermal state.
- History is stored in a local SQLite file (GRDB) or JSON in Application Support. It is never sent anywhere.

## Acceptance criteria
- [ ] A full Smart Care scan finishes in < 30 s on a typical Mac.
- [ ] "Run" performs only `safe` actions (enforced in code, unit tested).
- [ ] The scheduled scan runs while the app is closed and respects Low Power Mode.
- [ ] `cleaner care --json` gives the same results headlessly.
