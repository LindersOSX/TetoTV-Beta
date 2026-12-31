# Phone setup: Aniyomi repositories

The first-time encrypted phone setup accepts bundle schema 4 with
`aniyomi_anime_repository_urls` and `aniyomi_manga_repository_urls` in `sources`.
The old Seanime/torrent keys and structured account credentials stay unchanged.

The client checks companion health before advertising schema 4 and the current
Android/Manga capabilities. Older servers still receive the original creation
request, and the app retains parsing for bundle versions 1–3.

Repositories use the existing validated Aniyomi import path. Nothing installs
or grants extension trust automatically. Existing Manga/experimental feature
gates still apply. TV review and completion include Aniyomi repository counts.
Repository-only checkpoints restore storage and catalog metadata after a late
setup failure without altering installed extensions or approvals.

Verification: 139 focused Flutter tests passed, 3 platform-only tests skipped;
targeted analysis passed. The companion website has 293 passing tests and a
successful production build. Real provider sign-ins and a physical-device QR
setup were not performed. No APK was compiled for this follow-up.

Matching website source: `../Discord-Bot-fix` (sibling of this checkout).
Local design preview: http://127.0.0.1:4173/preview/setup.
Wispbyte was not deployed or restarted.
