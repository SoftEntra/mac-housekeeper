# 06 · Duplicates & Similar Photos

**Priority:** P1 · **Milestone:** v0.2 · **CleanMyMac equivalent:** My Clutter → Duplicates, Similar Images

## User value
Removes byte-identical copies (repeated downloads, copied folders) and near-identical photos (bursts, screenshots, edited copies) safely.

## A. Duplicate files

### Functional requirements
1. The user picks folders (Downloads, Documents, Desktop and Pictures by default). Minimum size defaults to 1 MB.
2. Results come in groups of identical files, showing the wasted space (size × (n − 1)).
3. **Auto-select** keeps one file per group by a chosen rule: newest, oldest, shortest path, or a preferred folder. The user can override it per group.
4. Always keep at least one copy per group. The app blocks selecting all copies.
5. A side-by-side preview (Quick Look) for each group.

### Technical approach (staged hashing, the dupeGuru/fdupes approach)
1. Walk the files (shared scanner) and **group by allocated size**. Unique sizes drop out.
2. **Partial hash:** hash the first and last 64 KB with xxHash64 (or CryptoKit SHA-256 for zero dependencies). Unique hashes drop out.
3. **Full hash:** stream-hash the remaining candidates in 1 MB chunks, in parallel and I/O-bound. Use BLAKE3 or SHA-256.
4. Optionally run a final byte-by-byte compare before deleting (paranoid mode).
5. Exclude **hard links** (same inode, so deleting one frees nothing) and warn that **APFS clones** "may not free space" (there is no cheap, reliable way to detect shared clone blocks, so this is a UI caveat only).
6. Skip package contents, `~/Library` and cloud placeholders (`SF_DATALESS`).

## B. Similar photos

### Functional requirements
1. Sources: user-chosen folders **and/or** the Apple Photos library.
2. Groups of visually similar images, with the "best" shot auto-suggested (highest resolution, sharpest, not a screenshot) and the others selected.
3. A sensitivity slider (strict to loose).
4. Photos-library deletions go through PhotoKit, so they land in **Recently Deleted** and need the system confirmation.

### Technical approach
- **Feature vectors:** run the Vision framework's `VNGenerateImageFeaturePrintRequest` on each image, then compare with `VNFeaturePrintObservation.computeDistance`. This works on-device and needs no model download.
- **Pre-clustering:** sort images by capture date (EXIF `DateTimeOriginal` via ImageIO, or `PHAsset.creationDate`) and compare only within time windows (for example 10 minutes). This avoids O(n²) work. Next, run a cheap **dHash** pre-filter.
- **Sharpness score:** variance of the Laplacian via Core Image or Accelerate (vImage), used to pick the best shot.
- **Photos library:** `PHPhotoLibrary.requestAuthorization(for: .readWrite)`, thumbnails via `PHImageManager` at about 300 px (fast), and `PHAssetChangeRequest.deleteAssets`.
- Thumbnails and feature prints are cached on disk, keyed by file id and mtime, so rescans are fast.

## Acceptance criteria
- [ ] Zero false positives in duplicate detection on fixtures (verified with byte compare).
- [ ] 100k files / 200 GB duplicate scan completes in < 5 min on SSD.
- [ ] Similar photos: ≥ 90% precision on a labelled burst-photo fixture set.
- [ ] Can't delete every member of a group.
- [ ] `cleaner dupes <paths> --json`.
