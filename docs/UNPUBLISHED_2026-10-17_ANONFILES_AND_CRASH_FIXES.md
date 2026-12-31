# AnonFiles config download and reported crash fixes (unpublished)

## Config download

The supplied short link `/s/u_TrenXyyHP` redirects to an HTML file page. The
primary Download control receives its same-origin `/content/v4?s=...` URL from
encoded static data. The previous importer deliberately rejected that page as
unsupported HTML, so no JSON was downloaded.

The config downloader now recognizes that specific host/control format. It can
read an ordinary marked href or decode the bounded Base64/XOR data table without
executing JavaScript, invoking the button, opening ads or creating a WebView.
It requires the control's upload identity to match the page, rejects ambiguous
or malformed tables, and accepts only the host's HTTPS `/content/v4` endpoint
with a single nonempty signed `s` parameter. Existing public-address DNS pinning,
redirect/body limits, JSON/schema validation, review and extension approval are
unchanged. Unknown formats still fail closed.

An opt-in live regression used the actual supplied AnonFiles short URL and the
production public-HTTPS transport. It followed the host redirect and decoded
button destination, retrieved 1,919,891 bytes, validated the TetoTV backup and
confirmed equality with the supplied local example without printing its contents.
The external AFTVnews code-resolution step was mocked in that live host test;
this does not claim an actual numeric code was tested end-to-end. No config was
applied, and no included plugin was installed or executed.

## Crash reports

Both supplied crash reports identify **1.0.82 (410062)** on ARM32 TV devices,
not the latest 1.0.83 APK. Their affected paths were still present in current
source and are now guarded:

- `BkpJ74j-3m-DQpq5Lf5w`: D-pad traversal queried geometry for an unlaid-out
  clipped/semantic control during a route or text-entry transition. Flutter
  reports an assertion in debug but `StateError` in release; the old guard
  handled only `FlutterError`. The shared shortcut now checks mounted/render
  readiness, recognizes that precise layout race in both modes, clears stale
  traversal history and leaves focus/scroll untouched for the transient frame.
  A true traversal edge still scrolls normally, and unrelated StateErrors are
  not hidden.
- `B-F6r57nCied5UU6wkcu`: Manage sources awaited a repository refresh, then used
  its Riverpod ref after the screen had closed. The refresh action now checks
  mounted state before reading another provider.

## Verification and delivery status

- AnonFiles/download/import focused run: **20 tests passed**, including the
  opt-in live host download and local example validation.
- Crash/navigation focused run: **15 tests passed**, including release/debug
  layout errors, a real clipped-control build/layout gap, recovery after layout,
  no spurious scrolling, unrelated-error propagation and a refresh completed
  after disposing the source screen.
- Combined account/import/extension, keyboard, Home/Settings, source navigation
  and localization regression run: **156 tests passed**.
- `flutter analyze --no-pub lib test`: **no issues found**.

The initial fixes were source-only; delivered build 410078 predates them.
Following the owner's subsequent compilation request, they are included in
**1.0.83+410079**. See `LOCAL_APK_2026-10-17_ANONFILES_CRASH_FIXES.md` for the
verified APK and checksum. No upload, publication, source ZIP replacement,
device install or physical-device retest was performed.
