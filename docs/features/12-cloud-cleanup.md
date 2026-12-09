# 12 · Cloud Cleanup

**Priority:** P3 · **Milestone:** v0.4 · **CleanMyMac equivalent:** Cloud Cleanup

## User value
iCloud Drive, Dropbox, Google Drive and OneDrive quietly keep downloaded copies of files on the disk. This feature shows how much local space each cloud uses and frees it by **removing local copies while keeping the files in the cloud**.

## Functional requirements
1. Detect cloud providers:
   - **iCloud Drive:** `~/Library/Mobile Documents`, plus Desktop & Documents sync.
   - **File Provider-based clouds:** `~/Library/CloudStorage/*` (Dropbox, GoogleDrive-*, OneDrive-*, Box).
2. Per provider, show the total cloud size seen locally and the space **actually downloaded**, with a list of the largest downloaded files.
3. Filter by kind, size and last opened.
4. **Remove download** (evict) for selected files or folders. The file stays visible as a cloud placeholder and re-downloads when opened.
5. Optional: show large files stored only in the cloud (no local space) to help users trim their cloud quota. Deletion there is a real delete and must say so clearly.

## Technical approach
- **Download state:** `URLResourceValues.ubiquitousItemDownloadingStatus` (`.current` / `.downloaded` / `.notDownloaded`) and `st_flags & SF_DATALESS` for File Provider placeholders. Local size comes from `totalFileAllocatedSize` (0 for dataless files).
- **Evict iCloud Drive items:** `FileManager.default.evictUbiquitousItem(at:)`, with `brctl evict <path>` as the fallback.
- **Evict File Provider items:** `fileproviderctl evict <path>` (system tool). If a provider refuses, show "Use <Provider> → Free up space" guidance.
- **Pinned files:** never evict files the provider marks "Always keep on this device". Read the provider's pin attribute and skip on unknown.

## Acceptance criteria
- [ ] After eviction the file still exists as a placeholder and opens (re-downloads) correctly.
- [ ] Reported reclaimable size matches the actual change in free space within 5%.
- [ ] Never deletes cloud content unless the user explicitly chooses "Delete from cloud".
