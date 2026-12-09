# Benchmarks

Budgets come from [docs/features/README.md §S5](features/README.md#s5-performance-budgets).
Measured 2026-12-09 on an Apple Silicon Mac (macOS 27.2, 494 GB APFS, about 2.0M files), using release builds of the `cleaner` CLI and `/usr/bin/time -l`.

> The machine was under heavy unrelated load during part of the run (load average up to 83, with a VM using about 180% CPU).
> Whole-disk timings varied by ±30% between runs, so the numbers below are the typical values, not best cases.

| Scenario | Budget | Result | Peak memory |
|---|---|---|---|
| Junk scan of a developer home folder (48.8 GB of junk found, ~400k files measured) | < 10 s | **7.1–9.6 s** | 21 MB |
| Smart Care (all five checks) | < 30 s | **~10 s** | 56–71 MB |
| Space Lens: full disk (`/`, 417 GB, 2.04M files) | < 60 s for ~2M files | **43–58 s** | 155–184 MB |
| Space Lens: home folder (284 GB) | — | 34–42 s | ~100 MB |
| Large & old files (Spotlight) | — | 1.0 s | 4 MB |
| Duplicates (Downloads, Documents, Desktop, Pictures; 29k files) | < 5 min for 100k files | 3.7 s | 158 MB |
| Security audit (normal) | — | 3.3 s | 13 MB |
| Monitor sample, live view every 2 s | < 1% CPU | **0.66%** (13 ms/sample) | — |
| Monitor sample, background every 30 s | < 1% CPU | **0.04%** | — |

## What changed during benchmarking

| Change | Effect |
|---|---|
| **Bug fix:** skip `/System/Volumes/Data` at any depth. It is the data volume that firmlinks already expose, it shares their device number, so `FTS_XDEV` did not stop it | The full-disk scan reported **822 GB on a 494 GB disk** (double counting). It now reports 417 GB |
| Space Lens fans out the first 3 directory levels into concurrent tasks | Full disk 57 s → 43 s (one huge `/Users` no longer runs on a single thread) |
| Folder sizing uses `getattrlistbulk(2)`, with `fts` as a fallback, and sizes rule items concurrently | Gradle rule 14.8 s → 3.2 s. Junk memory 56 MB → 21 MB. Sizes match `du` exactly |
| Broken-preferences check runs alongside the rule scan | −0.9 s on junk scans |
| Monitor caches process names and refreshes devices every 10 s | 39 ms → 13 ms per sample |

An A/B test of `getattrlistbulk` against `fts` *inside* Space Lens showed no measurable difference, because Space Lens is already parallel and I/O-bound. It keeps the simpler `fts` walker there.

## Re-running

```sh
swift build -c release --product cleaner
/usr/bin/time -l .build/release/cleaner junk >/dev/null
/usr/bin/time -l .build/release/cleaner du / --depth 0
CLEANER_PROFILE=1 swift test -c release --filter profile   # per-rule and monitor profiles
```
