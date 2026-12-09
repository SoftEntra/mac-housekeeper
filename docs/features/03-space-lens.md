# 03 · Space Lens: Disk Visualizer

**Priority:** P0 · **Milestone:** v0.1 · **CleanMyMac equivalent:** Space Lens

## User value
Answers "what is filling my disk?" in seconds with an interactive map, so users can find forgotten videos, VM images and old projects.

## Functional requirements
1. Pick a target: a whole volume (from `FileManager.mountedVolumeURLs`) or any folder, including by drag & drop.
2. Run a fast, incremental, cancellable scan that shows partial results while it runs.
3. **Two views:**
   - **Sunburst/bubble map** (the main view): rings of nested folders sized by allocated bytes. Click to drill down, use breadcrumbs to go back up, and hover for path and size.
   - **List view**: folder tree sorted by size, with a percent-of-parent bar.
4. Select any items across the tree, then act on them: Move to Trash (with the review sheet), Reveal in Finder, Quick Look, Copy path.
5. Show the volume summary bar: used, free, **purgeable** (`volumeAvailableCapacityForImportantUsageKey` − `volumeAvailableCapacityKey`), and the size of system data that couldn't be scanned.
6. Rescan only a subtree after a deletion instead of the whole disk.
7. Keep a cache of the last scan per volume so the app opens instantly, marked "scanned 2 h ago".

## Technical approach
- **Scanner** (`DiskAnalyzer` module):
  - Use `getattrlistbulk(2)` on each directory fd for speed. It returns name, type, allocated size, inode and flags in one syscall per batch, and is several times faster than `FileManager` on APFS. `fts` serves as the fallback.
  - Run a work-stealing parallel directory traversal on a bounded pool of threads (I/O-bound, so roughly 2× the core count). Results accumulate into an arena of compact nodes (`struct Node { nameIndex, parent, size, childCount, flags }`) so millions of files fit in memory.
  - **Correctness:** count hard links once by `(dev, ino)`; don't cross mount points (check `st_dev`) unless the user asks; skip firmlinks so `/System/Volumes/Data` isn't counted twice; skip **dataless cloud files** (`SF_DATALESS`), which take no local space; report APFS clones as a known limitation (shared blocks can't be identified cheaply).
  - Collect unreadable directories (TCC or permission errors) into an "Inaccessible" bucket with a Full Disk Access hint.
- **Rendering:** a SwiftUI `Canvas` that draws the arcs, limited to about 6 visible depth levels. Items smaller than 0.5° merge into a "smaller items" wedge. Hit-testing uses polar coordinates. Hover and selection run at 60 fps with 100k visible nodes.
- **Accessibility:** the list view is the accessible equivalent, and the chart exposes a VoiceOver summary of its top children.

## Edge cases
- Network volumes and very slow USB drives: show a warning and allow a per-volume timeout.
- Scanning `/` without Full Disk Access: still show results, and size the inaccessible areas through the volume's used capacity minus the scanned total ("Other / system").
- Deleting inside the map subtracts the size immediately, without waiting for a rescan.

## Acceptance criteria
- [ ] The scan total is within 1% of `du -sk` on test folders (excluding APFS clones).
- [ ] A scan of about 2M files on Apple Silicon finishes in under 60 s, using under 500 MB of memory.
- [ ] The UI stays responsive at all times (no main-thread work over 16 ms).
- [ ] `cleaner du <path> --depth 2 --json` works.
