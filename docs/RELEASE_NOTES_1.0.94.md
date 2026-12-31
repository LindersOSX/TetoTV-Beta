# TetoTV 1.0.94 Beta

> [!WARNING]
> No independent native-license review: This Beta has not received independent native-library licensing review. Automated checks verify the APK, native-source bundle, notices, pinned inputs, and checksums, but do not establish legal compliance or reproducible builds.

<!-- tetotv-android-version-code: 410094 -->

## Playback and sources

- Connect a compatible HTTPS stream add-on under **Settings → Services → Manage sources**. Its streams play inside TetoTV.
- Use a configured torrent manifest with direct playback or a linked Real-Debrid, TorBox, AllDebrid, or Premiumize account. Direct peer streaming remains opt-in.
- The Android APK and Windows installer exclude the Seanime and Aniyomi runtimes and their assets. Manga stays paused. Existing installations keep their libraries and saved source data. Old downloads that require an archived plugin stay paused.
- The Beta repository homepage has a new cover and app screenshots using the existing TetoTV branding.

## Release downloads

- Android installer — TetoTV-v1.0.94-universal.apk
- Windows installer — TetoTV-v1.0.94-build410094-windows-x64-release-setup.exe
- Application source — TetoTV-v1.0.94-source.zip
- Native playback source — TetoTV-v1.0.94-native-playback-sources.zip
- Android package and native source checksums — SHA256SUMS

- Android TV, Google TV, Fire TV, phones, and tablets use the universal ARM32 and ARM64 APK. Android 7.0 or Fire OS 6 is the minimum.
- Windows 10 and 11 x64 use the setup EXE. Current builds use the installer’s GitHub asset digest for update verification. Clients that still require the legacy update JSON can install the new EXE manually over their existing installation.
- The application source ZIP contains the shared Dart app and the Android and Windows build files. Native playback source and provenance are distributed separately.

## Building Android from source

1. Use Flutter 3.44.8 with Dart 3.12.2, JDK 17, Android SDK Platform 36 and Build Tools 36.0.0, NDK 28.2.13676358, and CMake 3.22.1. Flutter generates `android/local.properties` for the installed SDK.
2. Run `flutter pub get` with the included lockfile. Build or restore the pinned ARM32 and ARM64 native playback inputs from the matching native source bundle. Set `TETOTV_NATIVE_ARTIFACT_DIR` to their output directory.
3. Obtain the Discord Android SDK AAR separately under its license and configure it as described in `android/app/build.gradle.kts`.
4. Configure `android/key.properties` with the existing production signing key to create an upgrade. Keep signing files and credentials private.
5. Run `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.94 --build-number 410094`. Verify the ARM builds, signing certificate, package identity, native library hashes, and exclusion of the archived runtimes before publishing. Record the final APK native hashes in the release manifest.

## Building Windows from source

Use the Visual Studio C++ desktop toolchain with C++ ATL, Windows SDK, CMake, and the pinned native inputs in the [Windows build guide](https://github.com/LindersOSX/TetoTV-Beta/blob/v1.0.94/docs/BUILD_WINDOWS_DESKTOP.md). After the Flutter release build, create the x64 installer with `tool/release/build_windows_package.ps1` and verify its version and hash.
