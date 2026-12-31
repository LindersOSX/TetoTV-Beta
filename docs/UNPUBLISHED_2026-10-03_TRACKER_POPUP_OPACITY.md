# Tracker popup opacity clarification

The user clarified that the My List/tracker popup should be about 10%
see-through, not 10% opaque. Its outer surface now uses 90% opacity instead of
78%, keeping underlying artwork and text subdued. Text, controls, focus
outlines, layout, score/status behavior, and the existing no-blur background
are unchanged.

Responsive tracker-editor tests assert the new surface opacity. This supersedes
the 78% surface in the earlier Downloads search/default build. No version bump,
APK rebuild, publication, or shutdown is included in this edit.
