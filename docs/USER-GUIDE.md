# User guide

## Listening

Home opens your library, podcasts and radio, followed by horizontal shelves for saved albums, playlists and artists, Flow and discovery, history and settings. Each shelf shows up to twelve unique items, combining recent playback, recent additions and a daily rotating selection. Recent playlist playback uses the originating playlist identifier when available. Artists are matched by their identifiers in listening history. Where addition timestamps are absent, the service library order is used. The Songs tile opens the account’s saved songs. Search music by song, artist, album or playlist; live radio and podcasts have their own views. Tap a track to play in the displayed order or use Shuffle. Album tracks follow the original sequence where known. The mini-player opens Now Playing, where transport, queue, lyrics, favourites, playlist and link-sharing actions are available. Content availability depends on the service and subscription.

## Library and queues

Use the three-dot menu for song actions and long press for queue or selection actions. Drag a waiting queue row across the current track with shuffle off; playback stays on the current occurrence. The current track itself cannot be dragged. Sort collections by date or name and choose album grid or list. Previously loaded saved songs, albums, artists and playlists open from the account-owned metadata snapshot while the service refreshes as needed. A successful refresh can be reused for 60 seconds; pull down to refresh explicitly. If the network fails, the last displayed collection remains available. First-time loading still requires a service response. Playlist order changes require a complete, current list.

## Offline listening

Choose an album, playlist or track's download action. Additional requests join the persistent queue. Transfers are sequential; duplicate track IDs are merged and failures are skipped until manually retried. Downloads keeps its category controls above the results. Browse albums, artists, songs and playlists, or open Download queue to pause, resume, reorder or cancel pending tracks. There is no complete-album filter or background album scan. Cached original album sequences are reused; unknown offline positions are shown as a dash. Interrupted transfers restart at the beginning of the song. Storage estimates are approximate.

The main profile can listen offline for up to 30 days after successful paid-account verification; linked profiles require online verification at startup. Sign-out retains the library but locks offline access until the same account is verified. Downloads are service-encrypted, not exportable through the app; Share link copies a Deezer URL. See [privacy](../PRIVACY.md).

## Profiles and sign-in

Sign in through the private browser and finish sign-in after completing the official Deezer login. Switch between the main and authorised linked profiles from Home or Settings → Accounts and profiles → Switch profile. The app automatically replaces its process, preserving independent profile data. A brief transition is normal; if relaunch fails, reopen the launcher. Independent Family accounts are not listed. Linked profiles block explicit/unknown music and do not support podcast or radio playback; this is not a complete parental-control system.

Sign out from Accounts and profiles; it removes the shared credential, stops playback and returns to sign-in. Saved music, queues, preferences and pending changes remain locked on the device. Verify the same account online to regain access. Never share session credentials.

## Settings

| Section | Preferences |
| --- | --- |
| Accounts and profiles | Sign-in, linked profiles and sign-out. |
| Appearance | Ambience or Plain, Purple accent, Album grid, Text size, Spacing, Icon size, live preview and Languages. |
| Playback | Streaming quality, gapless playback, sleep timer, track preloading and Wi-Fi buffering. |
| Downloads | Download quality, Wi-Fi only, playlist updates, cache capacity, queue and storage. |
| Privacy and local data | Clear local listening history for the active profile after confirmation. |
| Link handling | Open a Deezer media link or use the copied link. |
| Casting (Experimental) | Optional Chromecast or DLNA; verified online playback only. |
| About and tools | Version, local audio test, pending changes and project repository. |

The language picker is under Appearance; names are ordered by their native display names. Track links open the containing album and highlight the requested track, rather than automatically playing it.

Appearance settings change the app's presentation, not the system. Compact spacing reduces row heights and padding; Comfortable increases them. Native dialogs and controls retain their system sizing. Cache capacity changes take effect after restart. Cast is experimental and may serve a transient decoded stream to the selected receiver; disconnected cache-based casting is not supported.

See [Interface languages](LANGUAGES.md) for locale coverage. For known restrictions and testing status, see [Compatibility](COMPATIBILITY.md).

## External Deezer links

DeejayFish accepts supported track, album, artist, playlist and podcast/show links on the recognised Deezer domains, including supported `link.deezer.com` short links. Native host associations depend on the platform. When prompted, choose DeejayFish or the browser; no playback starts automatically. Short links are expanded only after choosing DeejayFish, using a bounded, unauthenticated HTTPS redirect resolver. A short link that does not yield a supported redirect can be opened in the browser instead.

Only the main DeejayFish desktop entry registers for Deezer hosts. It does not register for generic HTTP or HTTPS links and does not replace the default browser. The earlier test-build chooser can be retired with the migration described in [Installation](INSTALLATION.md). Some Android apps and browser-internal navigation bypass native dispatch.
