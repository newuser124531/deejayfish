# Dependencies and build provenance

| Component | Pinned value / source |
|---|---|
| Sailfish builder | `ghcr.io/sailfishos-open/docker-sailfishos-builder-aarch64:5.2.0.15@sha256:3238a8434d0c678a3865ea38f2e55c78cca1d86e8deb9a07c0603cb314787008` |
| OpenDeezer | `v3.2.1`, commit `a32bef06b86b0eb7b62f69ca60b2574b3c402e73` |
| Go Linux ARM64 | `1.27.5`, SHA-256 `6646f0fca41f88090aef3ebbfc2b93a80b33c329f16f8a140302809eea0ebbdb` |
| golang.org/x/crypto | `v0.61.0` |
| golang.org/x/net | `v0.65.0` |
| golang.org/x/sys | `v0.51.0` |
| golang.org/x/text | `v0.45.0` |
| govulncheck | `v1.10.0` |
| Native target | Qt 5.6.3, C++11, Silica, Qt Multimedia, D-Bus, Qt Network, Qt Concurrent, ALSA, private Gecko WebView |

The build uses the verified upstream Go module files and checks the resolved security dependency versions without replacements. It pins the Go compiler, uses the public checksum database, verifies the modules, and runs tests, vet and an audited scan. See `tools/build-core.sh` and `tools/verify-go-deps.sh`.

The exact resolved graph, `go.mod`, `go.sum`, Go version, scanner status/report and builder RPM inventory are collected during the real build and installed under `/usr/share/harbour-deejayfish/build-provenance/`; upstream revision is installed alongside. The source archive includes declared pins, not a falsely precomputed resolved graph. The curation helper produces a CycloneDX inventory of the resolved Go components and preserves the SDK package list; this is not a complete native dependency SBOM. Collect full corresponding source and applicable dependency licence texts for any redistribution.

The builder refreshes SDK repositories and installs native BuildRequires. The prior log contained `NOKEY` warnings. This means repository trust and signatures need separate verification, and the build is not hermetic or proven bit-for-bit reproducible. A pinned container alone does not freeze mutable repositories. Verify OS runtime versions and known CVEs independently of govulncheck. Do not suppress warnings or trust arbitrary signing keys.

The build checks the SHA-256 preimages of `internal/deezer/client.go` and `corelib/deezercore.go` and applies `tools/profile-client.patch` to the already verified pinned checkout before tests, vet and scanning. The Sailfish patches are checked against the exact upstream files they modify.

The build, RPM inspection and curation use the already installed ARM64 SDK image ID `sha256:3238a8434d0c678a3865ea38f2e55c78cca1d86e8deb9a07c0603cb314787008` with `--rm --pull=never --platform linux/arm64`. After the existing profile patch, the build validates `tools/album-identity-preimages.sha256` and applies `tools/album-identity.patch`, then installs the strict album catalogue extension and tests. The pinned Go compiler is unchanged. Each build audits the resolved modules from the new engine.

The build applies `tools/no-file-export.patch` after the existing upstream patches, checks the exact post-patch preimage and rejects a generated core header containing decoded-file download or destination APIs.

The normal-user migration of obsolete chooser defaults uses `/bin/sh`, standard system file utilities and `xdg-mime` from `xdg-utils` during deployment. The installed application has no phone-side Python dependency and no generic chooser launcher.
