# 13 · Extensions Manager

**Priority:** P3 · **Milestone:** v0.4 · **CleanMyMac equivalent:** (CleanMyMac X) Extensions

## User value
One place to see and remove the add-ons that integrate into macOS and often outlive their apps: Safari extensions, Spotlight and Quick Look plugins, preference panes, Finder and share extensions, internet plugins, and audio plugins.

## Functional requirements
1. Categories with item, owning app, signer, enabled state and size:
   | Category | Source |
   |---|---|
   | App extensions (Finder Sync, Share, Widgets, Safari web extensions, Quick Look previews) | `pluginkit -mAvvv` (parse `+`/`-`/`!` state) |
   | Spotlight importers | `mdimport -L` / `~/Library/Spotlight`, `/Library/Spotlight` |
   | Legacy Quick Look generators | `qlmanage -m plugins`, `~/Library/QuickLook`, `/Library/QuickLook` |
   | Preference panes | `~/Library/PreferencePanes`, `/Library/PreferencePanes` |
   | Internet plug-ins | `~/Library/Internet Plug-Ins`, `/Library/Internet Plug-Ins` |
   | Audio plug-ins (AU/VST/VST3) | `~/Library/Audio/Plug-Ins/*`, `/Library/Audio/Plug-Ins/*` (expert) |
   | Kernel & system extensions | `kmutil showloaded`, `systemextensionsctl list` (read-only; removal guidance) |
   | Browser extensions | shared with [Security Audit](11-security-audit.md) |
2. Actions: enable or disable (`pluginkit -e use|ignore -i <bundle-id>`), remove (trash, via the helper for `/Library`), and Reveal in Finder.
3. Flag orphaned plugins whose owning app is gone (reusing the Uninstaller matching).

## Acceptance criteria
- [ ] Lists match what System Settings → Extensions shows.
- [ ] Disabling via pluginkit is reversible.
