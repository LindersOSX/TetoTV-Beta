# Local app source archive

Prepared 2026-10-10 for the project owner. This archive is the current Flutter app working source, not only the last Git commit and not the separate Wispbyte companion/server project.

Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-streaming-setup-focus-source.zip`.

Includes the latest Streaming setup fix: Left from Add with phone explicitly targets the selected debrid provider's QR-link action. If that action is disabled while a connection check runs, focus remains on Add with phone. The previous account focus fixes, Discord artwork/crash-safety changes and `tetotv.wisp.uno` companion configuration remain included.

## Contents and exclusions

Includes existing tracked files and non-ignored working files: app/platform source, local third-party adapters, assets, tests, dependency locks, documentation, license notices and build tools. The ZIP preserves paths beneath one `TetoTV-source-v1.0.82/` folder and contains a generated `SOURCE_MANIFEST.json` with SHA-256 digests of the included files.

Excludes Git history/metadata, build outputs, downloaded caches, node_modules, local SDK configuration, environment files, credential files, signing keys and old APK/ZIP archives. Safe example configuration files remain included. The original release signing key and the ignored Discord partner SDK AAR are deliberately not supplied.

## Building elsewhere

Start with README.md and the native/dependency build instructions under docs/ and tool/. Install the appropriate Flutter/Android toolchains and restore dependencies. Machine-local native build outputs and optional/proprietary SDK inputs must be rebuilt or obtained separately as described by the project; this is not a complete preconfigured build machine backup.

Configure your own local development/signing files using the supplied templates. Updating an already-installed production-signed app requires its original signing key, which is not in this source archive.

The owner-test APK was built with:

```text
flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub
```

102 setup/pairing tests and analysis of the two changed setup files passed before compilation. No physical-TV installation, public publication or live account linking was performed.
