# Phone setup: final extension installation step

Applies to the shared Android/Windows app. No new binaries or companion-site
deployment were produced for this follow-up.

After approving a setup sent from another device, the completion screen offers
**Continue** when enabled Seanime or Aniyomi repositories are saved. That opens
the same searchable extension catalog and explicit install/trust prompts used
by on-device onboarding. **Start TetoTV** then finishes the flow and opens Home.
Optional Discord linking remains available before continuing.

Eligibility is refreshed after importing the configuration, rather than reusing
the pre-import snapshot. Torrent manifests and HTTP stream add-ons alone do not
require extension installation. An offline repository does not hide this step.
Users choose what to install; adding repositories never silently installs or
trusts every executable in them.

A device-only checkpoint resumes this final page after restart. Back retains
the checkpoint; successful completion clears it. A failed completion write does
not discard it or reapply account credentials. The checkpoint is excluded from
portable exports and cleared when restoring another configuration.

The catalog heading scrolls with its content on short/large-text displays while
the final actions remain visible. The new status/error copy covers all six
interface languages.

Verification: 260 related Flutter tests passed, 1 existing opt-in test skipped;
`dart analyze lib test tool` passed. Widget captures were inspected at 960×540
and 390×844, and action/layout checks passed with enlarged text in all six
languages. No physical-device pairing, external extension download, or account
authorization was performed in these automated fixtures.
