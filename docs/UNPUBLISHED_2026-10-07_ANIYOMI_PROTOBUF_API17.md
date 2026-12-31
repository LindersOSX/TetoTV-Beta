# Unpublished checkpoint — Aniyomi binary catalogs and API 17

**Compilation follow-up:** the owner subsequently requested an APK. The
changes below are included in the verified local build documented in
`LOCAL_APK_1.0.82_ANIYOMI_PROTOBUF_API17_2026-10-07.md`. Source-only statements
describe the earlier edit checkpoint. No publication or site deployment was
performed.

Version remains **1.0.82+410062**. These changes are in the app source only;
the previously compiled APK does not contain them. No new APK, installation,
source archive, publication, Git commit/push, server deployment, or shutdown
was performed for this checkpoint. The phone-pairing service/site was not
changed.

## Report and cause

The owner supplied diagnostics `tetotv-diagnostics-VebVnAZnroiI8RwhcCS-.txt`
and this repository URL:

`https://github.com/Secozzi/aniyomi-extensions/raw/repo/index.pb`

The current public response is a gzip-compressed Protobuf catalog, not JSON.
The previous importer rejected that format. Its Jellyfin, Stremio, and Torbox
entries also require anime source API 17, whereas the native allowlist exposed
only APIs 14 and 16. The legacy `index.min.json` is an obsolete placeholder,
so falling back to that file would not fix this repository.

## Changes

- The app accepts JSON and inline Protobuf extension catalogs, compressed or
  uncompressed, using content detection rather than the URL filename.
- A first-party, bounded wire decoder preserves signed 64-bit source IDs
  exactly. Compressed input and inflated output are each capped at 2 MiB;
  fields, strings, extensions, and sources retain independent limits.
  Malformed wire data, duplicate singular fields, and unsupported delegated
  indexes are rejected. Existing public-HTTPS URL checks still apply.
- Anime API 17 uses base-source catalog methods and combined anime/episode or
  anime/season updates. APIs 14 and 16 keep their existing dispatch paths.
  Unsupported future API versions remain rejected.
- Manual entry displays fixed, localized error messages for malformed,
  unreachable, unsafe, oversized, delegated, or unsupported catalogs. Catalog
  diagnostics record operation, format, counts, and sanitized reason codes,
  never arbitrary exception text, repository URLs, or credentials.
- Compatibility provenance and legal notices identify the API 17 contract
  review against `aniyomiorg/extensions-lib` tag `v17`, commit
  `971ce96e76202bb35432fe71f92553e3ae40d01d`.

## Security and remaining scope

Repository import loads metadata only. It does not automatically download,
approve, install, or execute provider APKs. APK inspection, signer/version
checks, explicit trust, isolated execution, DNS pinning, redirect validation,
network restrictions, and revoke/recovery controls are unchanged.

**This is not end-to-end playback support for every entry in that catalog.**
The runtime still does not provide persistent extension account preferences
or arbitrary authenticated request headers. Extensions needing such account
configuration (including this Torbox extension) require separate integration
work. Private/local server access, commonly used by Jellyfin, also remains
unsupported. No third-party provider APK was downloaded or executed for these
checks, and no account credentials were supplied to an extension.

## Verification

- Affected Flutter regression checks: **228 passed, 1 skipped**. The skipped
  test is an explicit opt-in live-network test. Coverage includes JSON/binary
  catalogs, exact source IDs, gzip bounds, malformed input, safe-resource and
  trust checks, controller diagnostics, runtime gateway, source aggregation,
  unified-source navigation, phone-pairing import, and localization.
- Opt-in live test: **1 passed** using the supplied GitHub URL through the
  application's pinned HTTPS repository client. It followed the redirect to
  `raw.githubusercontent.com`, decoded the real catalog, and found all three
  API 17 entries. This test fetches metadata only, never executable APKs.
- Android unit tests: **377 passed** (84 compatibility-module tests and 293
  app tests), including a synthetic API 17 base-only source whose deprecated
  detail/episode methods deliberately fail if called.
- Targeted app analysis and scoped whitespace checks passed. These results
  do not represent physical-TV or authenticated-provider playback testing.
