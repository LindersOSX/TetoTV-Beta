# Discord split-part metadata across playback entry points

Status: implemented locally; not included in the previously compiled 1.0.83 APK
or source ZIP. No build, version change, upload or deployment was performed for
this fix.

## Report and cause

Downloads could publish the confirmed catalog part, while My List → Cached could
open an explicitly selected account file through isolated library playback.
That route parsed its title from the filename. Its asynchronous recovery only
returned artwork, discarding the verified part title and mapped episode number.
It also skipped recovery when artwork was already present. Number-only files
were not consistently parsed with their batch title.

## Changes

- One display-only presentation lookup supplies the full preferred catalog
  title, verified part-local episode when available, and safe public artwork.
  Both MPV and Media3 publish this through the shared Android/Discord path.
- Cached files use the same exact public matching/crosswalk logic as Downloads,
  regardless of whether the local Downloads feature is enabled. A surrounding
  catalog screen is never treated as proof of an unrelated selected file.
- Persisted matches recover their localized title and artwork by their exact
  catalog ID. Once a part is verified, missing artwork cannot replace it with a
  base-series poster.
- Title updates are published even when artwork is already present or missing.
  Late results are ignored during disposal, engine handoff or file replacement.
- Number-only files use the actual batch title. Unmatched Downloads retain the
  batch name; repeating the selected filename is not treated as batch evidence.
- Title-only poster recovery does not claim Episode 1 or guess a split-part
  episode offset. Missing/ambiguous crosswalks keep the safe filename fallback.

This is presentation-only. It does not modify saved matches, trackers, resume
checkpoints, playback selection, Watch Party identity or navigation capabilities.
Private Plex, Jellyfin, device and unmatched offline files remain excluded from
Discord sharing and public filename lookup. Public lookup failures do not block
playback. Only credential-free approved catalog-CDN artwork is recovered.

## Verification

- 100 tests passed: split-part route parity, account artwork/presentation,
  persisted matches, Android presence payloads, filename matching and
  Downloads/Cached launch regressions.
- 161 tests passed: Discord controller, MPV/Media3 consistency, library
  isolation/proxying, account-history manual playback, file/match dialogs,
  episode identity guards and manga Discord regressions.
- Parity cases cover all four Debrid services, English/Romaji preferences,
  local Downloads enabled/disabled, BLEACH continuing numbering and a separate
  fictional split-part family. Also covered: number-only batch files, missing
  covers, catalog outage/ID mismatch, unsafe input and private-library isolation.
- A whole-workspace analysis also encountered pre-existing warnings in generated
  `build/qa` copies. These generated files were not changed.
- Final app/test analysis (`flutter analyze --no-pub lib test`) passed with no
  issues. Formatting verification passed for all 11 changed Dart files.

## Device acceptance check (not yet performed)

Using the same split-part show/file, compare Downloads with My List → Cached on
both MPV and Media3. Check the Discord title, part, episode and artwork while
playing and paused, then change episodes and leave/reopen playback. Confirm that
the new presentation does not change the existing tracker or resume identity.
Discord may still truncate long titles visually; this change sends the full
preferred catalog title through the existing native presence limits.
