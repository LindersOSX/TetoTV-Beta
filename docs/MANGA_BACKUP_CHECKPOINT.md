# Manga data and backup checkpoint

Resumed after the user's 2026-09-05 pause. Local work only; no deployment,
publication, or APK assembly. Existing unrelated worktree changes were preserved.
The resumed history-only subtask is complete. No test/build process remains
active for this subtask.

## Implemented

- Additive database schema 14 migration: durable per-chapter progress,
  read/unread flags, bookmarks, position, and chapter snapshots. Backfills old
  latest-progress rows without removing the existing latest-per-title API.
- Library category/status, snapshot update timestamps/new-chapter counts,
  bounded owner-level latest query, and untruncated download maintenance query.
- Source migration preview plus explicit confirmed transactional copy of
  matched progress. Unique chapter numbers can match automatically; ambiguous
  matches require explicit mapping. Original title/history remain intact.
- Encrypted manga backup service: AES-256-GCM and PBKDF2-HMAC-SHA256 (600,000
  iterations), passphrase minimum 12 characters, bounded strict JSON schema,
  saved Seanime library titles, chapter state/snapshots, reader preferences,
  and encrypted protected manga identities. No account credentials, headers,
  signed page URLs, downloaded files, or raw device database are exported.
- Unsaved Seanime chapter history now joins the encrypted backup: strict
  extension/publication/chapter hashes, read/unread, bookmarks, position,
  timestamp, and explicit latest-reader flag. No unsaved title metadata,
  protected identities, or request capabilities are exported or reconstructed.
  Other profiles and legacy-provider history are excluded.
- History-only import restores the selected profile's matched hash keys without
  creating library titles. Existing-state and strictly-newer merge policies,
  newer resume-pointer protection, duplicate/title-overlap rejection, and
  history-change/clear stale-preview protection are covered by tests.
- Read-only import conflict/reconnection preview and explicit confirmed import.
  Newer-state merge and keep-existing policies; stale-preview protection;
  SQLite rollback with compensating secure-storage writes on failure.
- Android backup dialog with masked passphrases, preview/confirmation, busy
  guards, bounded mobile/TV layout, and privacy-safe errors.
- Narrow Android Storage Access Framework import/export bridge: transient
  document access, serialized pending operation, background streams, bounded
  UTF-8 decoding, and no broad storage permission.
- Dedicated `mangaBackupTranslations` catalog in
  `lib/core/localization/catalogs/manga_backup_strings.dart` for English,
  Spanish, Portuguese, French, Hindi, and German. Root owns registration/audit.

## Public integration points

- `MangaStore.latestProgressForOwner(ownerKey)` is one query capped at 500.
- `MangaStore.allDownloadJobs()` is untruncated for internal queue maintenance.
- `MangaStore.chapterHistoryForOwner(ownerKey)` and
  `latestHistoryForOwner(ownerKey)` read all owner records up to 50,000,
  explicitly failing above the limit instead of applying the UI's 500-row cap.
- `MangaLibraryService.previewSourceMigration(...)` and
  `confirmSourceMigration(plan, confirmed: true)`.
- `MangaBackupService.exportEncrypted(ownerKey: ..., passphrase: ...)`.
- `MangaBackupService.previewImport(encrypted: ..., passphrase: ...,
  ownerKey: ..., availableProviderIds: ...)`.
- `MangaBackupService.confirmImport(preview, confirmed: true,
  conflictPolicy: MangaBackupConflictPolicy.mergeNewer)`.
- `showMangaBackupDialog(BuildContext, WidgetRef)` returns whether import changed
  data. Root has integrated its launch entry.
- Import preview exposes `chapterRecords` (reading-state rows, not snapshots),
  `historyChapters`, and `conflictingHistoryChapters`. Result exposes
  `importedHistoryChapters`, also included in `importedChapters`.

## Encrypted history contract and limits

Payload version 1 now has optional `history`; older saved-library-only backups
remain readable. Each row contains exactly `sourceId`, `entryId`, `latest`, and
`progress`. The nested progress schema is identical to saved-title progress.
Hashes must use their canonical prefix and 40 lowercase hexadecimal characters.
An incoming saved-title identity cannot also appear in history. Duplicate
chapter records and multiple latest flags per title are rejected. Missing
history is accepted for old backups; explicit null or unknown fields are not.

Combined saved-title progress, catalog snapshots, and unsaved history are
limited to 50,000 records; per-saved-title bounds remain 10,000 progress rows and
10,000 snapshots. The separate 8 MiB plaintext, 12 MiB encrypted-envelope, and
bounded JSON-parser limits also apply. Export fails rather than truncating.
Export checks the same JSON structural limits used by import before encryption.
The envelope decoder permits its base64 ciphertext string up to the total
envelope cap; it no longer inherits the catalog parser's unrelated 64 KiB
single-string default. Decrypted strings still have strict schema field limits.
Saved-title limit remains fewer than 500. Preferences are allowlisted global
reader preferences plus saved-title series overrides; history-only rows do not
carry additional per-series preferences or source installation settings.

History reattaches when the same title is opened with the same extension's
stable identity under the selected profile. It does not discover or reinstall
extensions and does not create disconnected library entries. The preview
explains this and shows history/conflict counts in all supported UI languages.
SQL preview counts and fingerprints now share one transaction. Import writes
history inside the same transaction as saved-title state, with protected-write
compensation preserving the existing rollback contract.

## Verification

After resume:

- Targeted persistence, backup service, dialog, and Android Dart bridge run:
  37/37 passed in 1m38s using the real 600,000-iteration KDF. Includes the 50,001
  row rejection, strict history validation, merge/stale/rollback checks,
  backward-compatible import, and 960x540 / 390x844 preview confirmation layouts.
- Dedicated translation test checks all five locale maps and placeholders.
- Targeted analysis of 11 owned Dart files: no issues. The old braces lint is
  fixed. Owned tracked-file diff checks passed.
- Final service follow-up after the preview snapshot consistency adjustment:
  4/4 passed in 14 seconds. Covers selected-profile preview/roundtrip, stale
  history edits/clears, rollback preserving overwritten existing state while
  removing new bookmarks, and a 250-chapter import with ciphertext larger than
  64 KiB. Two cases rerun previous coverage and two are new regressions, for 39
  distinct targeted tests exercised across the resumed runs.

Before pause (not rerun during this resume):

- Manga persistence plus encrypted backup service: 16 tests passed.
- Backup dialog plus Dart Android bridge: 9 tests passed.
- Existing manga catalog/store plus database regression tests: 29 passed.
- Native codec/SAF contract: 4 tests passed with
  `:app:testDebugUnitTest`; changed Kotlin code compiled successfully.

## Root-owned integration remaining

Register/audit the dedicated translation catalog in root-owned localization
files and perform final integrated UX/device verification. Native bridge code,
schema migration, permissions, downloads, and source migration were unchanged
during this resume. No global suite, Gradle build, APK, iOS, publication, or
deployment was run for this resumed work.
