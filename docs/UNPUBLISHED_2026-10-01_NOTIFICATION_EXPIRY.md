# Bell notification expiry

Source-only change for version 2.0.77+410054. No APK was compiled or published
for this request. The earlier October 1 More/Media3 test APK predates this change.

- General announcements automatically leave the bell inbox at seven days from
  their original UTC publication timestamp, including already-stored notices.
- Typed app-update notifications are exempt. Existing manual dismissal and
  installed/superseded/channel reconciliation remain unchanged.
- Expiry uses the existing durable read/dismissal tombstone, not record deletion,
  so repeated remote feeds, app restarts and later clock corrections cannot
  revive a dismissed message. No database migration or bot change is needed.
- A local timer targets the next unread announcement's expiry while foregrounded.
  It pauses in the background, rechecks on resume and is canceled on disposal.
  No network call is required for expiry. Failed local writes retry with a bounded
  delay instead of a zero-delay loop.
- The open notification menu now observes the live inbox, keeping its contents
  and unread badge consistent when an announcement ages out.

Verification: 166 notification, updater, navigation, mobile-layout and
localization regression tests passed. Full Flutter analysis passed with no
issues. The change has not been physically tested on a TV.
