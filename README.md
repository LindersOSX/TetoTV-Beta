<p align="center">
  <img src="docs/screenshots/readme-cover.png" alt="TetoTV’s pink logo beside the TV Home screen with Continue Watching and Watch History" width="960">
</p>

<h1 align="center">TetoTV Beta</h1>

<p align="center">
  An anime player and library for Android TV, Google TV, Fire TV, Android phones and tablets, and Windows.
</p>

<p align="center">
  <a href="https://github.com/LindersOSX/TetoTV-Beta/releases/latest"><strong>Download the latest beta</strong></a>
  · <a href="#choose-a-playback-source">Playback setup</a>
  · <a href="https://discord.gg/juC6k7d4WY">Discord</a>
</p>

> [!NOTE]
> **Upcoming source update.** HTTPS streaming inside the app, direct torrents, and debrid are supported in the next build. Seanime and Aniyomi are excluded from the Android package. Their source is archived for future work, and Manga remains paused.

## Download and install

Get the Android APK or Windows installer from the [latest beta release](https://github.com/LindersOSX/TetoTV-Beta/releases/latest). The release page lists the changes and available builds.

| Device | Package |
| --- | --- |
| Android TV, Google TV, and Fire TV | Universal Android APK for ARM32 and ARM64. Requires Android 7.0 or Fire OS 6 or later. |
| Android phones and tablets | The same APK adapts to touch and smaller screens. |
| Windows 10 and 11 | Windows x64 installer. |

## Choose a playback source

TetoTV plays media from sources you configure. Use only media you have permission to access.

- **Debrid.** Link Real-Debrid, TorBox, AllDebrid, or Premiumize. Add your torrent manifest under **Settings → Services → Manage sources** to look up releases, or browse your debrid library from Downloads.
- **HTTPS streaming.** Connect a compatible HTTPS stream add-on under **Settings → Services → Manage sources**. Playback stays in TetoTV with the built-in player.
- **Direct torrent.** Add your torrent manifest and opt in to **Direct peer streaming** in Settings on a supported device. Direct streaming connects your device to peers, which can see your public IP address.
- **Your media.** Open local files, play completed downloads, or connect your own Plex or Jellyfin server.

## Playback and tracking

- Browse with a TV remote or switch to touch controls on Android phones and tablets.
- Set audio and subtitles, preview caption styling in Caption Studio, and adjust playback speed.
- Keep an on-device watchlist or link AniList, MyAnimeList, or SIMKL to sync progress.
- Queue supported episodes for offline playback or start a Watch Party for synchronized viewing.

| Playback setup on TV | Caption Studio |
| --- | --- |
| <img src="docs/screenshots/readme-playback-setup.png" alt="TetoTV TV setup with choices for audio and subtitle defaults, title language, text input, and automatic skipping" width="480"> | <img src="docs/screenshots/readme-caption-studio.png" alt="TetoTV Caption Studio with controls for subtitle size and vertical position beside a live preview" width="480"> |

*The gallery uses TetoTV interface captures with sample data.*

## Project links

- [Release history](https://github.com/LindersOSX/TetoTV-Beta/releases)
- [Direct torrent streaming](docs/DIRECT_TORRENT_STREAMING.md)
- [Update channels](docs/UPDATE_CHANNELS.md)
- [Content policy](CONTENT_POLICY.md) and [security policy](SECURITY.md)
- [Report a bug](https://github.com/LindersOSX/TetoTV-Beta/issues)
- [Source license](LICENSE)
