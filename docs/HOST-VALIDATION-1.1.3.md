# Host validation — 1.1.3

All 186 host regression tests passed without skips using the pinned upstream source preimages. New and extended fixtures verify saved-artist selection, contributor matching, daily deterministic rotation, uniqueness and the missing-date fallback; they also exercise three-shelf scheduling, failed-refresh retention, disconnect handling, translated labels and shared track typography.

The Go engine extensions, upstream patches, account rules, permissions, playback and offline-access implementation are unchanged. The C++ entry point changes only the application version. The exact prior release manifest is used by the upgrade helper. Obsolete version-specific publishing and upgrade helpers are retained in their historical tags, not the current checkout.

Host checks verify source contracts and executable JavaScript, C++ and Go fixtures. They do not establish native QML rendering, actual device performance or security certification. The native ARM64 build, vulnerability scan, scoped device audit, screenshots and visual acceptance remain to be completed on the target environment.
