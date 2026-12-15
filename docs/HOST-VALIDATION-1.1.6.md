# Host validation — 1.1.6

The host regression suite passed 199 tests, none skipped, with the pinned OpenDeezer source fixtures. Tests include legacy JSON and shell restore records, preserving independent browser choices, retry after partial restoration, conflicting records and symlink rejection. The source registration contract checks a single launcher with explicit Deezer host associations, no auxiliary desktop launchers, and unchanged main application permissions. Download-queue and offline-access tests retain the original behaviour.

All 46 translated locales have the same 229 catalogue keys. The suite checks literal QML lookup coverage and native locale codes. This does not establish complete localisation of every dynamic or advanced message, nor linguistic quality or rendered layout.

Engine, dependency pins and offline-access implementation are unchanged from the previous test build. ARM64 compilation, RPM verification, actual native link dispatch, live Deezer short-link resolution, device privacy and translation acceptance, and publication are not verified by host tests.
