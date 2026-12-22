# Baseline screenshots (P0.3)

Every module as it looked on 22 Dec 2026, before the redesign screens (Phase 2 onwards), in light and dark mode.
Use them for before/after comparisons (P9.3).

- Window: the default size, 1160×810 pt, saved at 1x as JPEG.
- Build: Debug, branch `perf-and-bugfix-pass`, with the Phase 1 design system in place. Smart Care already uses the
  early home-screen redesign; every other screen is the original design.
- Captured with the debug launch argument `-StartModule <module>` (see `AppState`), plus
  `-ApplePersistenceIgnoreState YES` and `-NSRequiresAquaSystemAppearance YES` (light) or `-AppleInterfaceStyle Dark`.
- Not captured: the menu bar popover, Settings, onboarding and sheets.

**Check before committing.** These screens show data from the Mac they were taken on: `loginItems`, `extensions`,
`permissions`, `history`, `monitor` (running processes), `maintenance` and `spaceLens` (folder names). Retake them
on a clean account, or blur them, if that data should not be public.
