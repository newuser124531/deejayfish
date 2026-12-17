# Device acceptance — DeejayFish 1.1.13

Use the inspected ARM64 RPM. Close DeejayFish, do not sign out, and record the saved track counts before updating. After updating, the app should open with the same account. If not, stop without deleting files.

| Test | Expected outcome |
| --- | --- |
| Launcher and cover | Supplied DeejayFish icon and name; normal start |
| Account and update | Same main account, saved count, settings and pending queue |
| Linked profiles | Switch automatically both ways; separate libraries remain intact |
| Music and album | Search keyboard stays open; album numbers, titles and durations fit; song and artist sizes match playlist, artist and Search rows; playback follows displayed order |
| Track transitions | Play a playlist across several automatic transitions with Gapless on, then restart the same playlist with Gapless off. Try Shuffle separately. The audible track, title and queue position should agree throughout. Check for brief unexpected audio or pauses at each boundary. |
| Playback queue | Drag across current track; overflow opens song actions; long press opens queue actions |
| Downloads | Open at header without any visible repositioning; tabs and filter remain accessible; browse locally; queue additional tracks; skip failed tracks |
| Appearance | Light/dark ambience, Plain, small/large text, visibly distinct Compact/Balanced/Comfortable, icon size and preview |
| Home shelves | Swipe all three shelves horizontally; up to 12 unique items each, long names wrap, artist and menu actions work; five history rows |
| Library loading | Albums, Artists, Songs and Playlists do not flash sorting hints or empty states during the first request |
| Language | Change to Euskara, Portuguese, Catalan, German, Japanese, Chinese variants and Arabic; verify labels, glyph rendering and navigation, persist after restart; switch to English |
| Settings | Accounts and profiles, Experience, Services and privacy; About and tools, language and history controls reachable; safe confirmation actions |
| Native links | Install the RPM on a user who has Android Deezer and has never run the repair. Leave DeejayFish closed. From Sailfish Messages, tap direct song, album, artist and playlist links and a current `link.deezer.com/s/` share. Select the single **DeejayFish** entry. Check exact titles and IDs from a cold start and with the app running. Verify the song page and its Play action, the existing playback queue, sign-in continuation, failed short-link retry and the browser option. Test an ordinary site and a TubeFish link. |
| Privacy | Confirm native incognito icon in light/dark ambience; clear local history with confirmation; verify the current song is not immediately re-added, other profiles are unchanged and saved music remains available |
| System media | Cover and lock-screen controls, Bluetooth, seek and pause |
| Offline | Existing saved songs play under verified main profile; account rules unchanged |
| Sign-out | Only test with reliable reauthentication; retained data is locked, not erased |
| Security | Run the scoped audit with Cast off; document findings |
| Distribution | On a phone with 1.1.11 installed, close DeejayFish and update directly to 1.1.13 through Harpoon. Confirm the transaction finishes, Harpoon reports the new version and the app opens with its existing settings. Reinstall 1.1.13 through Harpoon to test the regular path. Verify one app-grid icon after the next Sailfish login, then open a Deezer link. |

Record PASS, FAIL or UNVERIFIED with observed RPM version. Do not treat source tests as phone results.
