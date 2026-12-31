# Security policy

Newuser Deejay D is privately maintained. Report security concerns privately to the maintainer. Do not include passwords, session credentials, private media or raw authenticated logs.

## Access boundaries

- Sailjail permissions are Audio, Internet and WebView. An exclusive engine lock protects private storage. Actual sandbox confinement needs device testing.
- Sign-in uses a private WebView and scoped session import. The same verified account owns retained data. Independent Family accounts are excluded; linked profile identity is checked before access.
- Downloads are service-encrypted and account-bound; metadata relies on private permissions, not additional cryptographic isolation. The main profile's offline verification window is up to 30 days. Sign-out revokes offline access; reauthenticate the same account to unlock retained data.
- Decrypted file export APIs are removed at build time. Sharing copies links. This does not prevent privileged filesystem access or recording of audio output.
- The persistent download queue is bounded, sequential and account-checked. Failed tracks are skipped; network, identity and storage failures remain blocking conditions. Casting is opt-in, online-only and receiver-restricted; its local media stream is not encrypted.

## Build gate

The builder image, upstream revision, Go toolchain and dependencies are pinned. Verify module checksums, run native integration tests and `go vet`, then perform source-mode `govulncheck`. Curate only a new RPM with a matching source manifest and successful scan receipt. Never publish an unaudited development build. Review non-symbol-level findings and native libraries separately.

## Verification and limitations

Repeat `tools/security-device.sh` while the app is running and Cast is off. The script checks installed RPM verification, selected private-file permissions, process flags and TCP listeners. It is not a full sandbox, network or vulnerability assessment.

Outstanding for the current source snapshot: a fresh ARM64 build, scan and device acceptance, SDK RPM `NOKEY` signing-key provenance, comprehensive native dependency and runtime network review, physical casting tests and radio redirect behaviour. Do not import untrusted keys or bypass checks. Host checks and scoped device tests are not security certification.

See [compatibility](docs/COMPATIBILITY.md) and [dependencies](docs/DEPENDENCIES.md).

## Native link handling

Only the main application registers for explicit Deezer hosts and the Deezer scheme. Its existing Sailjail profile permits the named native browser receiver for explicit fallback. The obsolete generic browser launchers and profiles are removed. Supported media URLs are allowlisted, stripped of query/fragment data, and require confirmation. Short-link redirects use an isolated network manager, HTTPS, allowed hosts and media paths, finite redirect count and a timeout. Native bus activation, actual sandbox enforcement and browser fallback must be tested on the device. Link handling is not a network firewall.
