# Tracking focus, My List entry point, and full-height synopsis

Follow-up to the compiled Tracking profile layout. Version remains
2.0.78+410055. The user subsequently requested a local APK build after these
changes, followed by a forced PC shutdown only after the build is confirmed.
Publication and source ZIP updates are not part of this follow-up.

- Removed the top-right close icon from Tracking status, keeping the static
  avatar/service/username header. The footer Close button and remote Back
  remain available.
- Down from the score progress bar explicitly focuses Watching rather than
  relying on geometric navigation that can land on Completed. This applies
  both while reading the score and while adjusting it.
- Down exits adjustment mode without selecting a watch status, changing the
  score, or saving anything. The slider's standalone default behavior is
  unchanged when no parent destination is supplied.
- Removed the duplicate Tracking status action from More Info. My List on the
  main episode/details panel still opens the same score and status editor.
  More Info retains trailer, cast/crew, related series, and season download
  actions. It is omitted if none of those actions are available rather than
  leaving an empty menu. Main My List behavior and labels are unchanged.
- The TV information column now shares the poster's height. The synopsis uses
  its remaining height instead of the fixed 5/7/8-line cap, fits complete lines
  above the expand arrow, and retains the manually scrollable full reader.
  Compact/mobile previews keep their existing line cap. No automatic scrolling,
  periodic timer, or backdrop blur was added.
- Added eight focused regression cases across 1920x1080, 1280x720, 960x540,
  and 400x700, checking both adjustment modes with a Completed entry. Watching
  receives focus while Completed remains the saved/draft status and no write
  occurs. The footer Close control remains remotely accessible.
- All 308 regression tests across twenty-one files passed. Flutter analysis
  reported no issues, and edited source/tests were formatted.
- Logs: `build/qa/tracker-watching-focus-tests.log` and
  `build/qa/tracker-watching-focus-analyze.log`. Visual/editor checks and renders
  use `tracker-watching-focus-visual` and `tracker-editor-watching-focus`.
- Nine real-font visual checks passed for the More Info menu and full-height
  synopsis at 960x540, 1280x720, and 1920x1080; synopsis tests also exercise 1.5x
  text. Renders use `details-my-list-only` and `details-full-height-synopsis` in
  `build/qa`. Main editor renders were also checked after the header removal.
- Additional localization checks: `build/qa/details-synopsis-localization-tests.log`.

Actual TV remote confirmation remains a device check after installing the APK.

## Confirmed local APK

Compiled and verified 2.0.78+410055 after all the changes above. Production
package and signer are unchanged; ARM32 and ARM64, minimum API 24, v2/v3
signatures, 16KB ZIP alignment, and all twenty native entries were verified.
The sixteen pinned dependency binaries match the checked-in BOM, and the four
application/JNI entries match the current Gradle outputs. No BOM was changed.

- Current APK: `build/fire-tv/v2.0.78/TetoTV-v2.0.78-universal.apk`.
- Immutable copy: `build/local-tests/2026-10-03-watching-focus-synopsis/TetoTV-v2.0.78-watching-focus-synopsis-test.apk`.
- Bytes: 66,234,222.
- SHA256: `1FC86516FD654DBBEB916D2117B556EFABC4A714A6B0D7E597E6B0B0653C28E0`.
- Previous APK preserved as `build/fire-tv/v2.0.78/TetoTV-v2.0.78-before-watching-focus-synopsis.apk`
  with SHA256 `04871A6394EFE70BDFAD5629876544DA9A5BAC5D2A2979926194A0689640F415`.
- Build and verification logs: `build/qa/tracker-watching-focus-apk-build.log`
  and `build/qa/tracker-watching-focus-apk-verification.log`.

The existing future-Kotlin-plugin migration warning is non-blocking. Nothing
was uploaded/published, and neither a source ZIP nor publication/license-review
gates were modified. The user-requested forced shutdown may now be scheduled
after saving this record and delivering the verified APK location.
