# Building and publishing

## Requirements

Use the existing ARM64 Sailfish builder image `sha256:3238a8434d0c678a3865ea38f2e55c78cca1d86e8deb9a07c0603cb314787008` (`ghcr.io/sailfishos-open/docker-sailfishos-builder-aarch64:5.2.0.15`). Docker Desktop, Python 3, Git, GitHub CLI and the standard macOS ZIP/checksum tools are required. Node and a C++ compiler enable additional host fixtures. Do not modify the original image. Build dependencies are installed in a disposable container from configured Jolla repositories.

The source ZIP and `SOURCE-SHA256SUMS` describe the exact release. `build.sh` uses `--rm --pull=never --platform linux/arm64`, runs host checks, builds the pinned engine and RPM, and records an inspection receipt. Go compiler and modules are pinned; `go mod verify`, `go vet` and source-mode `govulncheck` are required for the audited release. Do not disable the scan to publish. SDK RPM signing-key warnings remain a separate provenance issue.

```sh
OD_SECURITY_SCAN=1 sh build.sh
sh tools/test-legacy-upgrade.sh "$(python3 tools/select_rpm.py)"
python3 tools/curate-release.py ~/Downloads/newuser-deejay-d-1.1.25.zip release-output
```

Curation validates the inspected RPM, source archive inventory, embedded source checksums, scan receipt and SDK upgrade receipt. The SDK checks exercise upgrades from the published 1.1.24, 1.1.23, 1.1.22, 1.1.20, 1.1.19, 1.1.18, 1.1.17, 1.1.16, 1.1.15 and 1.1.11 package headers. Never edit the source after manifest generation or reuse an old RPM for changed source. If a build fails, extract a fresh copy into a new directory.

## Publishing

Authenticate GitHub CLI as `newuser124531`. From the extracted source, run `python3 tools/apply-1.1.25.py --check /path/to/repo`, then build, run the SDK upgrade checks, check the device upgrade and curate the release. Run the same apply command without `--check` in a clean checkout at the published `v1.1.24` tag. Commit with the noreply identity `362872423+newuser124531@users.noreply.github.com`, tag `v1.1.25`, push the release commit to `main` together with its tag, and run `sh tools/publish-public-1.1.25-deejayfish.sh /path/to/release-output`. The publishing script creates a GitHub prerelease for testing in Harpoon.

See [Installation](INSTALLATION.md), [Dependencies](DEPENDENCIES.md) and [Maintenance](MAINTENANCE.md).
