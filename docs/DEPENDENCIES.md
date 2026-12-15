# Dependencies and build provenance

| Component | Pinned value / source |
|---|---|
| Sailfish builder | `ghcr.io/sailfishos-open/docker-sailfishos-builder-aarch64:5.2.0.15@sha256:3238a8434d0c678a3865ea38f2e55c78cca1d86e8deb9a07c0603cb314787008` |
| OpenDeezer | `v3.1.4`, commit `8c86ea179ac622c4ac03fc41e6dcacd228fdc492` |
| Go Linux ARM64 | `1.27.5`, SHA-256 `6646f0fca41f88090aef3ebbfc2b93a80b33c329f16f8a140302809eea0ebbdb` |
| golang.org/x/crypto | `v0.60.0` |
| golang.org/x/net | `v0.64.0` |
| golang.org/x/sys | `v0.50.0` |
| golang.org/x/text | `v0.44.0` |
| govulncheck | `v1.10.0` |
| Native target | Qt 5.6.3, C++11, Silica, Qt Multimedia, D-Bus, Qt Network, Qt Concurrent, ALSA, private Gecko WebView |

The build uses the reviewed pins: Go 1.27.5 and x/net v0.64.0. Other direct module pins and the scanner are unchanged. The official Linux ARM64 archive checksum is recorded above; the tagged x/net v0.64.0 go.mod requires Go 1.26.0 and the existing x/crypto, x/sys and x/text versions (plus x/term v0.48.0). Fixed-version thresholds are not proof of a clean fresh scan. See `tools/build-core.sh`, `tools/upgrade-go-deps.sh`, `rpm/harbour-deejayfish.spec` and `harbour-deejayfish.pro`. The build enforces `GOTOOLCHAIN=local`, HTTPS Go proxy and public checksum database, exact upgraded versions without replacements, module verification, tests, vet and an audited scan by default.

The exact resolved graph, `go.mod`, `go.sum`, Go version, scanner status/report and builder RPM inventory are collected during the real build and installed under `/usr/share/harbour-deejayfish/build-provenance/`; upstream revision is installed alongside. The source archive includes declared pins, not a falsely precomputed resolved graph. The curation helper produces a CycloneDX inventory of the resolved Go components and preserves the SDK package list; this is not a complete native dependency SBOM. Collect full corresponding source and applicable dependency licence texts for any redistribution.

The builder refreshes SDK repositories and installs native BuildRequires. The prior log contained `NOKEY` warnings. This means repository trust and signatures need separate verification, and the build is not hermetic or proven bit-for-bit reproducible. A pinned container alone does not freeze mutable repositories. Verify OS runtime versions and known CVEs independently of govulncheck. Do not suppress warnings or trust arbitrary signing keys.

The build checks the SHA-256 preimages of `internal/deezer/client.go` and `corelib/deezercore.go` and applies `tools/profile-client.patch` to the already verified pinned checkout before tests, vet and scanning. The supplied upstream ZIP was used to prepare the patch; it is not bundled with the release or substituted for the pinned build fetch.

The build, RPM inspection and curation use the already installed ARM64 SDK image ID `sha256:3238a8434d0c678a3865ea38f2e55c78cca1d86e8deb9a07c0603cb314787008` with `--rm --pull=never --platform linux/arm64`. After the existing profile patch, the build validates `tools/album-identity-preimages.sha256` and applies `tools/album-identity.patch`, then installs the strict album catalogue extension and tests. The pinned Go compiler and module versions are unchanged; the audit still must pass on every actual build.

The build applies `tools/no-file-export.patch` after the existing upstream patches, checks the exact post-patch preimage and rejects a generated core header containing decoded-file download or destination APIs. Dependency pins are unchanged.

The normal-user migration of obsolete chooser defaults uses `/bin/sh`, standard system file utilities and `xdg-mime` from `xdg-utils` during deployment. The installed application has no phone-side Python dependency and no generic chooser launcher.
