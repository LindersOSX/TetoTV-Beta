# Unpublished Watch Party, Calendar, and UI fixes — 2026-10-01

Source remains `2.0.78+410055`. Subsequently compiled into a local signed APK
at the user's request. No new source archive, commit, push, or GitHub release
was produced. The previously shared 2.0.78 source ZIP still predates these edits.

## Requested changes

- Removed tracker-brand tags from My List posters, preserving linked trackers,
  list mutations, profile controls, and failure messages.
- Watch Party room entry accepts every decimal digit, including 0 and 1, in
  both the TetoTV keypad and Android keyboard. Codes still require eight digits;
  the client does not promise that an entered code exists on the room service.
  Diagnostic room-code redaction covers the same complete digit range.
- Calendar and release reminders follow complete Watching and Planning lists
  from all linked trackers, rather than Home's capped twenty-item shelves.
  Account changes and list edits invalidate those inputs automatically. Calendar
  still displays known scheduled airings, not fabricated premiere dates.
- Episode-browser backdrop blur is disabled. Page transitions and all browser
  focus transitions are immediate; the external focus outline/glow remains.
  Unrelated dialogs and the global blur preference are unchanged.
- Related-series watch-order labels use a neutral, theme-aware compact strip
  beneath the poster, with a subtle outline instead of an accent-bordered
  overlay obscuring the artwork.
- Navigation expansion never changes the logo's size or position. Lettering
  is optically aligned with the fixed logo and may fit the available width.

## Host closing-player investigation

The supplied report was reduced by the support server: its general event list
retained old events and did not include the recent teardown sequence. The user
confirmed that Closing player persisted more than thirty seconds, while the
TV's Home/Netflix buttons could still leave TetoTV. This does not establish the
exact failing native operation or prove an entire-device freeze.

The exiting engine is detached from Watch Party commands before teardown.
Caller waits for decoder release are bounded at twelve seconds, after earlier
bounded cleanup stages. A timed-out native release retains ownership: retries
join that operation and never start a second release or force a route pop.
Late success/failure stays observed. Synchronous release failures can be retried.

A delayed recovery screen takes remote focus in its own scope, exposes Retry,
and accepts Back to retry. Select is no longer swallowed by the player-root key
handler. Native transport commands remain blocked during teardown. A small
newest-first, sanitized playerReleaseHistory section preserves recent close
evidence independently of support-server compaction of the general event ring.

The original host-close problem still requires a real-TV retest; do not claim
that the supplied diagnostics prove a root cause or a confirmed hardware fix.

## Verification

- Full Flutter analysis: no issues.
- Focused 23-file regression suite: 431 tests passed. Includes tracker sync,
  account refresh, calendar/reminders, both keyboards, My List, related-series,
  episode navigation/blur, optical logo alignment, close retry/late completion,
  Media3 deadlines, player teardown ownership, and diagnostic sanitization.
- Latest logs: `build/qa/watch-party-calendar-ui-analysis.log` and
  `build/qa/watch-party-calendar-ui-final-tests.log`.

No GitHub publication was requested here. Prior publication restrictions and
the user's later APK-only instruction remain in effect.

## Local APK compiled October 1, 2026

- Latest build: `build/fire-tv/v2.0.78/TetoTV-v2.0.78-universal.apk`.
- Same verified build archived separately at
  `build/local-tests/2026-10-01-watch-party-calendar-polish/TetoTV-v2.0.78-watch-party-calendar-polish-test.apk`.
- Prior APK preserved as
  `build/fire-tv/v2.0.78/TetoTV-v2.0.78-before-watch-party-calendar-polish.apk`.
- Package `dev.animetv.anime_tv`, version `2.0.78`, Android code `410055`,
  minimum Android API 24, ARM32 and ARM64.
- Production signing identity and v2/v3 signatures verified; 16KB alignment
  verified; twenty native libraries present; all sixteen pinned dependency
  hashes verified. The four source-built application/JNI outputs are not
  compared against old release hashes. No release BOM was modified.
- Size: 66,075,370 bytes.
- SHA-256: `83AC62B4F0C9E4F638C62D45E30163C9E22FDD4FA1E31DB8CAB60128B21107B1`.
- Logs: `build/qa/watch-party-calendar-polish-apk-build.log` and
  `build/qa/watch-party-calendar-polish-apk-verification.log`.
- Existing future Kotlin plugin compatibility warnings were non-blocking.
  The APK is a local replacement build, not an automatically discoverable
  update. The original host-close issue still needs a real-TV retest.
