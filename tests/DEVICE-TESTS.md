# Device acceptance — DeejayFish 1.1.0

Use the inspected ARM64 RPM. Close DeejayFish, do not sign out, and record the saved track counts before updating. After updating, the app should open with the same account. If not, stop without deleting files.

| Test | Expected outcome |
| --- | --- |
| Launcher and cover | Supplied DeejayFish icon and name; normal start |
| Account and update | Same main account, saved count, settings and pending queue |
| Linked profiles | Switch automatically both ways; separate libraries remain intact |
| Music and album | Search keyboard stays open; album numbers, titles and durations fit; playback follows displayed order |
| Playback queue | Drag across current track; overflow opens song actions; long press opens queue actions |
| Downloads | Open at header without any visible repositioning; tabs and filter remain accessible; browse locally; queue additional tracks; skip failed tracks |
| Appearance | Light/dark ambience, Plain, small/large text, visibly distinct Compact/Balanced/Comfortable, icon size and preview |
| Home shelves | Swipe each shelf horizontally; up to 12 unique items, long titles wrap, menu actions work; five history rows |
| Library loading | Albums, Artists, Songs and Playlists do not flash sorting hints or empty states during the first request |
| Language | Change to Portuguese, Catalan, German, Japanese and Chinese; verify labels and navigation, persist after restart; switch to English |
| Settings | Six concise routes, no app-information page; original controls remain reachable; safe confirmation actions |
| System media | Cover and lock-screen controls, Bluetooth, seek and pause |
| Offline | Existing saved songs play under verified main profile; account rules unchanged |
| Sign-out | Only test with reliable reauthentication; retained data is locked, not erased |
| Security | Run the scoped audit with Cast off; document findings |
| Distribution | Verify private release, read-only Harpoon token and next upgrade |

Record PASS, FAIL or UNVERIFIED with observed RPM version. Do not treat source tests as phone results.
