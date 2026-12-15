# Device acceptance — DeejayFish 1.0.0

Use the inspected ARM64 RPM. Close DeejayFish, do not sign out, and record the saved track counts before updating. After updating, the app should open with the same account. If not, stop without deleting files.

| Test | Expected outcome |
| --- | --- |
| Launcher and cover | Supplied DeejayFish icon and name; normal start |
| Account and update | Same main account, saved count, settings and pending queue |
| Linked profiles | Switch automatically both ways; separate libraries remain intact |
| Music and album | Search keyboard stays open; album numbers, titles and durations fit; playback follows displayed order |
| Playback queue | Drag across current track; overflow opens song actions; long press opens queue actions |
| Downloads | Open at header; browse locally; queue additional tracks; skip failed tracks |
| Appearance | Light/dark ambience, Plain, small/large text, Compact/Comfortable, icon size and preview |
| Settings | All six sections and original controls remain reachable; safe confirmation actions |
| System media | Cover and lock-screen controls, Bluetooth, seek and pause |
| Offline | Existing saved songs play under verified main profile; account rules unchanged |
| Sign-out | Only test with reliable reauthentication; retained data is locked, not erased |
| Security | Run the scoped audit with Cast off; document findings |
| Distribution | Verify private release, read-only Harpoon token and next upgrade |

Record PASS, FAIL or UNVERIFIED with observed RPM version. Do not treat source tests as phone results.
