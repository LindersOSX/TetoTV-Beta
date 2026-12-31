# Companion domain migration: 2026-10-09

The maintainer selected `https://tetotv.wisp.uno` for the fresh Wispbyte server
and next APK. No local-TV-hosting migration was implemented.

Updated app defaults cover tracker pairing, source pairing, encrypted phone
setup, Watch Party, crash reports, diagnostics, the read-only announcement feed,
and the fixed first-party aggregate presence receiver. Its strict hostname
validation now matches the new first-party host; it was not widened to arbitrary
receivers. Privacy documentation points to the same host.

Saved tracker-broker overrides for the previous first-party Wispbyte host migrate
to the current configured origin, just like the older retired broker override.
Explicit unrelated HTTPS broker overrides are preserved. Existing credentials
are not reset. Expired/old pairing sessions may need a new code on the new host.

The fresh server package uses the new `PUBLIC_BASE_URL` default and includes
new-origin configuration, callback, port, dependency, persistence, and migration
instructions. Private tokens/OAuth secrets must be configured on Wispbyte, not
shipped in the APK or public upload archive. AniList/MAL callbacks and any GitHub
webhook URL must be updated for the new origin. Keep the old service/registration
available while old APKs are still supported, or plan the cutover explicitly.

This source change does not update installed APKs. A newly compiled APK is
required. Domain routing/TLS and live provider authentication must be checked
after the maintainer deploys the new server. No production deployment or APK
build was performed as part of the packaging request.

The owner subsequently requested compilation after their fresh server started.
The signed local test APK is `../TetoTV-v1.0.82-new-domain-universal.apk`.
Build and verification details are in `LOCAL_APK_1.0.82_NEW_DOMAIN_2026-10-09.md`.
This follow-up did not install or publish the APK or test live provider sign-in.
