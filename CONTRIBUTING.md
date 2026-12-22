# Contributing to Mac Housekeeper

Thanks for helping. Mac Housekeeper deletes files on people's Macs, so **safety comes before features**.

## Getting started

```sh
brew install xcodegen
make app        # generates MacHousekeeper.xcodeproj and builds the app
make cli        # builds the `cleaner` command-line tool
open MacHousekeeper.xcodeproj
```

The Xcode project is generated from `project.yml` and is not committed. Edit `project.yml`, not the `.xcodeproj`.

## Layout

| Path | What |
|---|---|
| `Sources/CleanerKit/` | All logic, no UI. One folder per feature (Junk, Apps, DiskAnalyzer, …) plus `Core/` |
| `Sources/CleanerKit/Rules/` | YAML cleanup rules, security IOCs and updater mappings |
| `Sources/CleanerCLI/` | The `cleaner` command |
| `Sources/CleanerHelper/` | Privileged daemon (root). Keep it tiny |
| `Sources/CleanerAgent/` | Background login item for scheduled scans and alerts |
| `App/` | SwiftUI app |
| `docs/` | Research, feature specs, build plan |

## Adding a cleanup rule (no Swift needed)

1. Add an entry to a file in `Sources/CleanerKit/Rules/junk/` (or `browsers/`). The format is in `docs/features/README.md` §S3 and `Rules/schema.json`.
2. Choose the safety level honestly. `safe` is for data that the app regenerates without anyone noticing. Anything else is `review`. Anything the user could regret is `expert`.
3. Set `requiresAppClosed` when the app must not be running.
4. Run `make rules` and `python3 scripts/validate_rules.py` (needs `pip install pyyaml jsonschema`), then check the result with `cleaner junk --dry-run`.

You can test rules locally without rebuilding: put YAML files in `~/Library/Application Support/Cleaner/Rules/junk/`.

## Safety rules for code

- Scans must never modify anything.
- Every removal goes through `CleanupExecutor`, which re-checks `SafetyGuard` and writes to the `Journal`.
- Never weaken `SafetyGuard` or `HelperPathPolicy` without a maintainer review.
- The helper accepts only typed, allowlisted operations. Never add a "run this command" XPC call.
- Use `Shell.run` with argument arrays. Never build shell strings.
- No telemetry, analytics or crash reporters. Network access must be opt-in and visible in the UI.

## Style

Run `swiftlint lint --strict` before opening a PR (CI enforces it). Review `swiftlint --fix` changes before committing: its autocorrect can change behaviour (see the notes in `.swiftlint.yml`).


Swift 6 with strict concurrency, 4-space indentation, and clear names over comments. UI text should be short and honest: don't claim speed boosts.

## License

By contributing, you agree that your contributions are licensed under the GPL-3.0.
