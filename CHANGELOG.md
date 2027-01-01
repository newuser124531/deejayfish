# Changelog

## 1.1.27

- Refresh the repository documentation and Newuser artwork.

## 1.1.26

- Rename the RPM and GitHub repository to `harbour-deejayd`.
- Preserve the Sailjail identity, Deezer link callback and account storage. Replace stale chooser references to the old package when registering links.

## 1.1.25

- Reconnect interrupted audio and track lookups when Sailfish switches between Wi-Fi and mobile data.
- Reload a stalled or missing cover for the current track after the connection returns.

## 1.1.24

- Rename the project to Newuser Deejay D and show **Deejay D** in the Sailfish launcher and link chooser.
- Use the vinyl-record artwork in the launcher and app cover. Keep the existing package ID and storage paths for in-place updates.

## 1.1.23

- Keep the queue at the same scroll position when using **Move to play next**.

## 1.1.22

- Apply queue edits that arrive during a track handoff as soon as playback can accept them. Keep preloaded audio when an edit leaves the next song in place.

## 1.1.21

- Restore dragging and **Move to play next** in shuffled queues, including shuffled downloads.
- Keep the edited play order when adding or removing songs in Shuffle. Turning Shuffle off shows the underlying collection order.
- Keep prepared audio flowing at track boundaries and fade in a late successor after a faded tail.

## 1.1.20

- Restore DeejayFish as the launcher, cover and media player name.
- Update installation instructions, the illustrated getting-started guide and licence notices.

## 1.1.19

- Start Shuffle Play with the selected collection and skip unavailable first picks. Show the actual play order in the queue and keep Shuffle selected.
- Search within a playlist by song, artist or album. Play a match without dropping the rest of the playlist.

## 1.1.18

- Prepare the actual next song before the current one finishes, including in Shuffle and Repeat. Keep separate boundary fades when Gapless is off and look-ahead is on.

## 1.1.17

- Rename the app to DeejayFish for Deezer and update the launcher and cover icon.
- Keep the existing package ID and storage paths so users can upgrade in place.

## 1.1.16

- Add a per-profile choice of phone storage or a mounted ext4 microSD card for the encrypted audio cache.
- Move downloaded music locally and verify the copy before changing the storage location.
- Browse or create a folder on the microSD card. Load storage choices independently of library usage and show progress and cancellation during a move.
- Fix a QML syntax error that prevented Manage storage from opening in the first test build.

## 1.1.15

- Suspend local audio output after five seconds of idle time so Sailfish can suspend the audio sink. Thanks to @solboki for the contribution.
- Retry device recovery after a failed restart and test repeated resume attempts.
- Verify RPM upgrades from 1.1.14 and the legacy 1.1.11 build before publishing.

## 1.1.14

- Upgrade the playback engine to OpenDeezer 3.2.1. Online playback follows entitled track replacements supplied by Deezer and advances past unavailable tracks.
- Save entitled Deezer replacements for offline playback under the original library track.

## 1.1.13

- Add a versioned RPM trigger for Harpoon upgrades from 1.1.11. It releases the stalled legacy cache watchdog so the original RPM transaction can finish.

## 1.1.12

- Run the Sailfish application cache refresh and chooser setup in systemd-managed jobs so RPM upgrades and reinstalls can finish.

## 1.1.11

- Refresh the Sailfish application cache and chooser registration with portable deadlines and isolated subprocess output.
- Fill the end of each audio block from the next track when gapless playback has it ready. Keep the next track’s playback position through the handoff.
- Fade the last few milliseconds before a natural break. Discard delayed preloads when their track or queue has changed.

## 1.1.10

- Remove the obsolete user launcher symlink on upgrade so DeejayFish appears once in the Sailfish app grid. Deezer links use the installed launcher.

## 1.1.9

- Reorganise the native link receiver, short-link resolver and sign-in handoff.
- Publish the screenshot gallery and update the listening, offline and installation guides.

## 1.1.8

- Register Deezer links in the current Sailfish session during installation and for each user at sign-in. DeejayFish and Android Deezer can both appear in the Open link chooser.

## 1.1.7

- Open Deezer links directly on the song, album, artist or playlist page through Sailfish's Open link chooser.
- Support the landing redirects used by current Deezer short shares and resume the same destination after sign-in.
- Refresh the Deezer host associations after installation and enable Sailfish D-Bus activation.

## 1.1.6

- Replace generic browser chooser registrations with a single Deezer-specific application entry and safely retire legacy routing records.
- Simplify Link handling settings and extend all translated locales to a common 229-entry catalogue.
- No engine or offline-access changes.

Versions 1.1.4 and 1.1.5 were test builds; this release applies directly to the published 1.1.3 source.

## 1.1.5

- Add explicit native Deezer link confirmation, supported short-share redirects and an optional reversible HTTP/HTTPS chooser that preserves existing TubeFish routing.
- Replace the phone-side Python setup utility with a shell implementation and reject unexpected Python runtime requirements during RPM inspection.
- Simplify Privacy and local data to clear-local-history confirmation and the native incognito icon.
- Expand locale coverage to 47 codes, adding core translations for 29 locales, including Euskara.
- Rename the saved-song tile and collection to Songs. Preserve profile separation, encrypted downloads and offline authorisation.

Version 1.1.4 was an unpublished test build superseded by this version.

## 1.1.3

- Add saved artists to Home with the shared shelf selection and idle refresh scheduler.
- Rename the saved-song collection to Songs in library and remove the Downloads count from Home.
- Use consistent song-title and artist-metadata sizes across collections, Search and Home history.
- Consolidate repository documentation, document interface conventions, and retain matching historical source archives in Git releases.

## 1.1.2

- Stable collection headers and debounced local filtering; consistent section spacing across Home and Discover.
- Punctuated track numbers, compact podcast icons and consistent action-row typography.
- Grouped settings, sorted language picker, local history controls, in-app Deezer links and About and tools.
- Versioned library snapshots, indexed saved-track membership, direct cache lookup and targeted artwork refresh.
- Existing authentication, playback and encrypted offline safeguards retained.

## 1.1.1

- Show cached account-owned collections immediately, deduplicate in-flight requests and briefly reuse a freshly verified metadata snapshot. Refresh remains available explicitly.
- Refresh Home shelves one at a time when the Home page is idle; lazily render shelf artwork and preserve unchanged shelf positions.
- Reduce unnecessary top insets, shelf whitespace, and album and episode row padding. Balanced density is slightly tighter, without changing system fonts or global display settings.

## 1.1.0

- Fixed Downloads category controls; removed delayed scroll-to-top and transient sort hints.
- Reordered Home with horizontal shelves of up to 12 saved albums and 12 saved playlists, followed by discovery and five history entries.
- Redesigned album detail headers and track rows; wider title areas, aligned track numbers and reduced duplicate metadata.
- Stronger compact and comfortable density settings, concise settings and 18-locale primary-interface localisation.
- No changes to account verification, offline expiry, service encryption or export controls.

## 1.0.0

- Native Sailfish music interface with vinyl-fish artwork, library browsing, discovery, numbered album tracks and queue editing.
- Grouped settings, live appearance preview, optional plain background and independent text, icon and spacing preferences.
- Encrypted offline listening, persistent transfer queue and account-bound access, including linked profiles.
- Link-only sharing, no decoded-file export and experimental online casting.
- Current installation, build, privacy and security documentation; screenshot slots for device captures.
