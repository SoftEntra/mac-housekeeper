# 04 · Large & Old Files

**Priority:** P0 · **Milestone:** v0.1 · **CleanMyMac equivalent:** My Clutter → Large & Old Files

## User value
A flat, filterable list of the biggest and least-recently-used files in the user's folders, which surfaces "forgotten" space faster than browsing.

## Functional requirements
1. Default scope is the home folder (excluding `~/Library`). The user can add or remove folders and external volumes.
2. Filters:
   - **Size:** > 50 MB, > 100 MB, > 1 GB, or a custom value.
   - **Last opened:** > 1 month, > 6 months, > 1 year.
   - **Kind:** video, archive, disk image, audio, document, other.
3. Group by kind, by size bucket, or by access date. Sort by size, name or date.
4. Each row shows a thumbnail (QuickLookThumbnailing), the path, size, last-opened date and kind.
5. Actions: Move to Trash, Reveal in Finder, Quick Look, Exclude folder.

## Technical approach
- **Fast path:** Spotlight via `NSMetadataQuery` with the predicate `kMDItemFSSize > N AND kMDItemLastUsedDate < D`, scoped to the chosen folders. It returns results almost instantly when Spotlight indexing is enabled.
- **Fallback:** the Space Lens scanner (shared `DiskAnalyzer` index) when Spotlight is disabled, the volume isn't indexed, or the query returns implausibly few results. If a Space Lens scan is cached, use it.
- **Kinds:** `UTType` conformance (`.movie`, `.archive`, `.diskImage`, `.audio`, `.content`).
- "Last opened" falls back to `contentAccessDate` when `kMDItemLastUsedDate` is missing, and the UI labels it "approx.".

## Edge cases
- Files inside packages (`.photoslibrary`, `.app`, `.fcpbundle`): show the package as one item, and never offer to delete files inside it.
- Files in iCloud Drive that are not downloaded: hide them, because they use no local space (see [Cloud Cleanup](12-cloud-cleanup.md)).

## Acceptance criteria
- [ ] Spotlight path and fallback scanner return the same set on a fixture folder.
- [ ] Never lists files inside package bundles.
- [ ] `cleaner large --min 500MB --older 180d --json` works.
