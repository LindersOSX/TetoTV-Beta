# Unpublished: saved-match artwork and profile-menu lifecycle

## Reported issues

- Discord still showed the TetoTV fallback for BLEACH opened from Your Debrid
  Library, despite the earlier unmatched-filename artwork recovery.
- Incident `-EJxeWPmV6SeVm9aqZeM`, app `1.0.82 (410062)`, TV / ARM32:
  `Cannot use "ref" after the widget was disposed`, in the profile-switch
  callback in `main_navigation_bar.dart` after awaiting a profile change.

## Changes

- Saved download matches retain catalog IDs but do not serialize cover URLs.
  Matched Debrid files use the catalog-player route rather than the unmatched
  library route. The previous artwork listener only handled the latter.
- Missing artwork now recovers using the exact confirmed AniList ID. Returned
  IDs must agree; title searches cannot replace a confirmed season/split part.
- The same non-blocking listener serves MPV and Media3 and republishes the media
  session when the cover arrives. Empty/whitespace route covers count as missing.
  Catalog outages retain the fallback without preventing playback.
- Public artwork remains credential-free and restricted to the existing catalog
  CDN policy. Private Plex/Jellyfin/device/library requests cannot use an
  attached catalog ID to bypass the existing isolation boundary. Unmatched
  Debrid account files retain their existing safe filename recovery.
- Profile switching captures the app-scoped controllers before awaiting, so
  clearing the local selection and selecting the tracker can finish even if
  switching profiles removes the originating header.
- Profile-menu results are ignored if the originating header was already
  disposed before a selection was made.

## Verification

- The three new lifecycle tests failed against the previous code, including
  the exact reported profile-switch line, then passed after the fix.
- Eight new artwork tests cover persisted matched playback, exact-ID checks,
  catalog failure, invalid IDs, private-library isolation, unmatched accounts,
  empty covers, and the shared lifecycle-safe player wiring.
- 129 tests passed across 12 artwork, playback, download matching, profile, My
  List and Media3 test files.

A new [local test APK](LOCAL_APK_1.0.82_ARTWORK_PROFILE_FIX_2026-10-10.md) was
subsequently compiled with these fixes, retaining `1.0.82 (410062)`. Earlier
delivered test APKs remain unchanged and do not contain these latest fixes.
No source archive was rebuilt. Live Discord artwork on the physical TV still
needs retesting; no device-side success is claimed here.
