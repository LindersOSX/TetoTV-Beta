# Windows torrent worker — local test implementation

The trusted helper compiles TetoTV's existing Android `DirectTorrentManager.kt`
and `DirectTorrentPolicy.kt` unchanged apart from an opt-in Windows filename
policy. Two small JVM filesystem adapters replace Context.cacheDir and StatFs.
This is not an Android emulator or an APK-extension runtime.

The shared flow requires the existing explicit direct-torrent consent. Merely
probing capability loads JNI but does not create a SessionManager or contact
trackers, DHT or peers. Starting a user-selected release enables peer traffic;
the user's IP is visible to peers, as disclosed by the Android consent panel.
Only one active lease, one verified episode, 6 GiB of selected-file storage,
256 MiB free-space reserve, bounded requests and a session-token loopback URL
are allowed. The downloader copies that loopback stream to the user's managed
download folder; it does not persist magnets/tokens in the job database.

The helper accepts only a private, length-bounded stdin/stdout protocol. It
cannot load extensions, execute commands or receive app credentials. Flutter
launches the fixed bundled JVM with a clean environment and structured arguments.
Windows verifies the child's parent and executable path and attaches a
kill-on-close Job Object before any peer operation. EOF, app exit or parent
crash ends the worker. This process separation is fault containment, **not a
security sandbox for arbitrary third-party code**. Do not reuse it for APKs.

## Pinned inputs / notices

- Shared source-built libtorrent4j Java API 2.1.0-38, SHA-256
  `cb86224533873de990b24360a8ba26cb66286a0842eac3b4facc58a7370fcf91`.
- Official Maven Windows x64 JNI JAR 2.1.0-38:
  <https://repo.maven.apache.org/maven2/org/libtorrent4j/libtorrent4j-windows/2.1.0-38/libtorrent4j-windows-2.1.0-38.jar>.
  SHA-256 `293a2598c406794bb6f948b70ea9fe5c1caef848833bc73031a76e58a7386e89`.
  Upstream sources/build recipes: <https://github.com/aldenml/libtorrent4j/tree/v2.1.0-38>.
  This Windows test JNI is an upstream binary, **not** the Android source-built
  JNI. Android's source-built publication policy is unchanged. Included component
  notices do not establish complete corresponding-source evidence for this binary.
- Microsoft OpenJDK 17.0.20+8-LTS x64, implementor Microsoft-14653939, local
  release source marker `86816d517259`, reduced with jlink. No system Java
  installation is required to run the packaged app. The complete module legal
  directory, GPLv2/Classpath Exception and assembly notices stay under `java/legal/`.
  Vendor source/build information: <https://github.com/microsoft/openjdk> and
  <https://learn.microsoft.com/en-us/java/openjdk/>.
- Kotlin stdlib 2.3.20 (Apache-2.0), from Android's checksum-approved Gradle
  graph. Compiler-only JARs are not bundled. Sources:
  <https://github.com/JetBrains/kotlin/tree/v2.3.20>.

The generated runtime manifest records every input-source hash and output hash.
CMake refuses a missing/stale helper; it does not download or substitute a DLL.
Retain these notices. Before public redistribution, stage the exact corresponding
sources/build recipes and obtain the same native-license release review required
for Android. This document is not a substitute for a source offer or that review.

## Verification limits

The build probe checks JNI loading, exact version, byte ranges, episode matching
and Windows path rejection without creating peer traffic. Dart tests cover
framing, validation, cancellation, loopback downloads and partial-file recovery.
The native smoke test verifies bundled launch, parent ownership and capability.
Actual torrent playback/seeking/download/cancellation and parent-crash cleanup
still require controlled real-device acceptance; synthetic tests do not certify
internet torrents, 4K playback, HDR or every release filename.
