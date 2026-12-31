# Episode controls, panel centering, and blur preference — unpublished

- Centered the landscape playback panel independently of the poster and description, including balanced spacing below the panel. Smaller viewports retain scrolling when controls cannot fit.
- Removed the number selector and step arrows from the details panel. Added a compact selector to the top-right of Browse All Episodes; narrow screens place it below the heading. Typed entry validates the range, jumps to the correct page, and keeps keyboard focus stable. Up from the first grid row reaches the selector; Down returns to the selected card. Selecting a card returns to Browse All Episodes on the details page.
- The embedded episode browser no longer samples/blurs the live details UI. It uses one repaint-isolated, 480-pixel cached artwork background with sigma 2 and a 92%-opaque themed overlay. The covered details page is offstage with its tickers disabled. These changes reduce blur/rendering work; no physical Fire TV frame timings were measured.
- Added Blur effects to Display Studio (Effects & motion). Enabled by default for fresh/existing installs without a stored value. A saved opt-out survives reload. Apply persists the draft, and visual Reset defaults re-enables it.
- Added an app-wide inherited blur scope covering navigation, modal barriers, player chrome, details artwork, and the episode-browser background. Focus shadows and outlines remain unchanged when blur is disabled.
- Refined navigation branding using visible artwork/capital sizing and a shared text baseline. Themed Teto and contrasting TV colors are preserved.

Verification: 235 tests passed across details, episode browser, display studio, settings persistence, navigation, blur barriers, expandable synopsis, and localization; widget-render visual checks passed. No APK was compiled for these source changes. The previously delivered expandable-description APK predates this checkpoint. Version remains 2.0.77+410054.
