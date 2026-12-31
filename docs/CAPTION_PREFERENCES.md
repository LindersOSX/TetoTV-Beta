# Caption preference scope

During playback open **Closed captions → Caption Studio → Save captions for**.

For a quick series default, choose a caption track (or Off), then hold the **CC**
button. Windows also supports right-clicking CC. The current language/track role/Off choice,
appearance, position and timing are saved only for this series; global defaults
are unchanged. The caption menu also includes **Save captions for this series**.
A confirmation appears after the save succeeds. Videos without a stable series
ID cannot create a series default.

- **This series:** save caption mode, preferred language, text/background and
  outline styling, size and positioning for the current catalog series and
  its next episodes. Another series retains its own settings or global defaults.
- **Global — all series:** update the global defaults and opt this series back
  into them. Explicit overrides on other series are retained.

Manual caption-track choices follow the selected scope. Series defaults remember
the language and whether the selected track is Full, Signs/Songs (including
Forced), or CC/SDH, not a track ID or sidecar URL. This survives changed track
numbers and ordering in later episodes and works with Media3 and MPV. Labels
must identify the role; unlabeled tracks cannot reliably be distinguished.
If the role is unavailable, a same-language fallback is used without replacing
the saved preference; a matching late-arriving track can still take over.
Changing appearance preserves that preference; choosing Automatic mode or a
different language in Caption Studio resets it to default track selection.
If the saved language is missing, TetoTV does not silently
select an unrelated language; a matching late-arriving track can still be used.

Caption Studio opened from Settings edits global defaults. Playback without a
stable catalog series ID also uses global defaults. Existing explicit series
language/Off choices are preserved; legacy appearance snapshots do not override
global styling unless the user explicitly saves new series settings. Image or
burned-in captions cannot be repositioned/restyled as text cues.

## Windows presentation

Windows retains the main TetoTV navigation and artwork layout. Its player uses a
compact HUD with pointer seeking, grouped volume/window controls, tooltips and
the existing keyboard/controller actions. Audio, captions and playback speed
use vertical, scrollable menus with explicit Close and Escape dismissal. Late
track discovery continues to update the open menu.

The Watch Party panel is smaller, has a click-to-copy code and Close button, and
keeps its room active when dismissed. Settings use compact category tabs,
single-column grouped rows, interactive switches and smaller choice dialogs.
These Windows-only presentation changes do not enable the retired desktop shell
or change Android phone/TV layouts.
