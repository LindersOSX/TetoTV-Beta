# SQLite native assets — 1.0.84

Windows SQLite support resolves `sqflite_common_ffi` and the locked `sqlite3`
Dart package 3.5.2. That package's native-assets hook also contributes a bundled
SQLite library to Android, although Android's application database still uses
the existing sqflite backend. No database migration or alternate Android
database engine was introduced for this release.

The immutable upstream package release is
https://github.com/simolus3/sqlite3.dart/releases/tag/sqlite3-3.5.2.
Its `sqlite3/lib/src/hook/asset_hashes.dart` pins the original library downloads:

- `libsqlite3.arm.android.so`: `a42fa9d0f5c006d30b000d4904bc497705191c5d7330b178618546004295bb49`
- `libsqlite3.arm64.android.so`: `0c2d3bfc8c87abceb21ed72a4bb49964121c5fe1a8ef3848d83ba907d01b6161`

Android Gradle strips these before packaging. The final stripped hashes/sizes
are separately pinned in `tool/release/native_playback_manifest.json` and match
the current Gradle stripped outputs. Both ARM libraries have 16 KiB ELF LOAD
alignment. The strict APK allowlist now has 22 entries, not the older 20; no
unexpected library is silently ignored and no prior native pin was weakened.

Upstream hook/build source and download recipes remain in the locked Dart
package and the upstream tag. SQLite's deliverable code has a public-domain
dedication: https://sqlite.org/copyright.html. The Dart wrapper is MIT licensed
Copyright (c) 2020 Simon Binder; its full license is retained in Flutter's
generated package licenses. This inventory is not an independent legal review
or a claim that these native assets were compiled by TetoTV.
