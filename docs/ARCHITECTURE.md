# Architecture

The frontend is Qt 5.6.3 QML/Sailfish Silica. `src/engine.cpp` exposes account, playback, library, queue and cache operations to QML. Native Go code builds from OpenDeezer v3.1.4 (`8c86ea179ac622c4ac03fc41e6dcacd228fdc492`) with pinned, checked local patches and `engine-extension/`. The C++ frontend links the engine statically; playback, MPRIS and relaunch use native code. No Android layer is required.

`qml/components/` contains shared presentation components, including the plain/ambience page surface, action rows, collection controls, artwork and mini-player. Settings uses a section-based navigation layer over the same underlying preferences. See [interface conventions](INTERFACE.md) for shared typography, spacing and shelf behaviour. `qml/pages/` contains task-specific pages.

The original Qt application and Sailjail storage identifiers are intentionally preserved. The root private directory is locked using `QLockFile`; primary data stays in its original location and linked profiles use account-specific subdirectories. Shared credentials are not duplicated. Profile switching tears down the engine and replaces its process before reopening the selected context. Account identity is verified before library access. Sign-out revokes offline authorisation and locks retained data. Appearance and language preferences are device-wide and change no access rules.

Offline audio remains service-encrypted. The build removes upstream decoded-file export APIs; sharing is link-only. Cast is a separate experimental online receiver path. See [Privacy](../PRIVACY.md) and [Security](../SECURITY.md).
