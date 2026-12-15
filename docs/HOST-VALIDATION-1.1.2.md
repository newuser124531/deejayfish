# Host validation — 1.1.2

184 host regression tests passed without skips, including the pinned upstream fixtures. New checks cover canonical Deezer URL parsing, language sorting and display names, local history guards, versioned library replies and scroll-aware Home scheduling. Source-level layout checks cover stable collection headers, shared shelf spacing, number punctuation, podcast icons, grouped settings and artwork invalidation. These are not Silica rendering tests.

The Go engine extensions, dependency versions, core build procedure and existing authentication and offline-access policy are unchanged. The C++ changes are confined to library metadata, history controls, saved-track membership, cache lookup and artwork scheduling. No system browser handler is installed.

Native ARM64 compilation, vulnerability scan, on-device timing, layout acceptance and security smoke tests are pending. Compare performance using repeatable device workloads before drawing conclusions about latency or memory. The source package and Git upgrade are verified separately.
