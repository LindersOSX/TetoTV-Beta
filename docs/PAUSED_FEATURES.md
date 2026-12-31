# Archived source runtimes

Android builds use HTTPS stream add-ons, direct torrents, and supported debrid
services. Local files, completed downloads, and personal libraries also play
in TetoTV. Direct peer streaming is opt-in.

Seanime and Aniyomi are archived. Android build inputs exclude the extension
worker services, native runtimes, and their assets. Old plugin downloads are
paused, and settings restore skips archived plugin executables. Existing source
preferences, media, Manga libraries, and installed plugin data stay on the
device. The Manga reader remains paused.

There is no app setting to restore either executable plugin runtime. Restoring
one requires reviewing the local source archive, reconnecting the build inputs,
and producing a new build.

The release APK verifier rejects QuickJS libraries and archived plugin assets.
The APK's native manifest must be regenerated and reviewed against the final
signed build before publishing.
