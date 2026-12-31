# Watch Party show previews — October 14, 2026

## Behavior

When a room host opens an anime's details page, the Watch Party media card shows
that show's catalog title and public cover before an episode starts. Guests see
the same selection after their normal room refresh. The status says that the
host is browsing / choosing an episode, rather than inventing an episode number
or claiming playback has started.

Only the visible details route publishes a preview. Opening another show updates
the selection, and Back to the previous details page restores that show's
preview. Rapid changes are serialized so the latest visible show wins.

Previews are separate from playable media, playback revisions, the timeline,
resynchronization, and participant readiness. A preview does not call the native
player, open a stream, or start playback. Real episode information takes priority
and clears the preview when playback starts. Late preview responses cannot
replace a playing episode or reconnect a room that has been left.

## App and service contract

- Host-only `PUT /v1/watch-parties/{code}/preview`, with the existing room token
  in the authorization header and a public catalog `media` payload.
- Room snapshots add optional `preview_media` and `preview_revision` fields.
- Preview metadata is bounded catalog identity only: AniList ID, titles, year,
  movie discriminator, and an allowlisted public HTTPS cover.
- Episode numbers, source descriptors, stream URLs, private file names,
  credentials, and timeline fingerprints/profiles are excluded.
- The service rejects a late preview write once playable media is present.
  Host transfer clears the previous host's browsing selection.
- Preview revision guards prevent older polling responses rolling artwork back.
- Service maximum protocol is 6; baseline protocol remains 2 for shipped APKs.
- Older services remain usable. The host sees the selected show locally with a
  translated notice that the server needs updating to share previews with guests.
  Unsupported endpoints are not repeatedly retried during the room session.

The existing card styling, TV focus behavior and compact layout are retained.
New presentation strings are translated in all six supported languages. The
browser room's existing now-playing text also indicates the host's browsed show.

## Verification

- Show-preview and details integration tests: 33 passed, including 16 new cases.
- Server regression suite: 299 passed across 17 current test files.
- Maintained app-source analysis (`lib`, `test`, `integration_test`, `tool`): clean.
- Localization audit: 4,759 keys; no missing translations or raw-string findings.
- Bundled server startup smoke test passed with HTTP/Discord networking mocked.
- Full app regression suite: 5,018 passed, 52 skipped, no failures, with test
  concurrency limited to four. The first run had an unrelated local manga-image
  timing failure; the complete manga reader test file passed all 52 tests on
  recheck, and the final complete suite passed without manga source changes.

No physical TV/phone or production room was exercised for this change. No server
was deployed or restarted, and no Discord login or message was sent.

## Delivery

Compiled on request as `1.0.82+410069`; see
`LOCAL_APK_2026-10-14_WATCH_PARTY_SHOW_PREVIEWS.md` for artifact and verification
details. The previous `1.0.82+410068` APK does not contain this feature.

Prepared existing-install server update:

`C:/Users/Lindows/Documents/Android TV/TetoTV-Wispbyte-watch-party-previews-2026-10-14.zip`

It contains only `tetotv.js` and `WATCH-PARTY-PREVIEWS-README.txt` at the archive
root. Back up the installed `tetotv.js`, stop the server, replace only that file,
and restart with startup main file `tetotv.js`. Preserve `.env`, `package.json`,
`package-lock.json` and `node_modules`; there are no new configuration values or
dependencies. Restarting ends active in-memory Watch Party rooms. This is not a
fresh-install package. Both the updated app and service are needed for guests to
receive previews.

- ZIP SHA-256: `fcdca34f9798902a016bb9bf1a06dbba7ced53b21bbfa0674dadeceebf5eb650`
- Bundle SHA-256: `513348de33cabce245d6d6ef9f37ebfee30b28d9cef8da6a33f6655ebe6b4deb`
- Bundle size: 627,592 bytes.

Verification logs are in the app/server `build/watch-party-preview-*.log` files.
