# Building and publishing

## Requirements

Use the existing ARM64 Sailfish builder image `sha256:3238a8434d0c678a3865ea38f2e55c78cca1d86e8deb9a07c0603cb314787008` (`ghcr.io/sailfishos-open/docker-sailfishos-builder-aarch64:5.2.0.15`). Docker Desktop, Python 3, Git, GitHub CLI and the standard macOS ZIP/checksum tools are required. Node and a C++ compiler enable additional host fixtures. Do not modify the original image. Build dependencies are installed in a disposable container from configured Jolla repositories.

The source ZIP and `SOURCE-SHA256SUMS` describe the exact release. `build.sh` uses `--rm --pull=never --platform linux/arm64`, runs host checks, builds the pinned engine and RPM, and records an inspection receipt. Go compiler and modules are pinned; `go mod verify`, `go vet` and source-mode `govulncheck` are required for the audited release. Do not disable the scan to publish. SDK RPM signing-key warnings remain a separate provenance issue.

```sh
OD_SECURITY_SCAN=1 sh build.sh
sh tools/test-clean-install.sh "$(python3 tools/select_rpm.py)"
python3 tools/curate-release.py ~/Downloads/newuser-deejay-d-1.1.26.zip release-output
```

Curation validates the inspected RPM, source archive inventory, embedded source checksums, scan receipt and SDK install receipt. The SDK check removes the published 1.1.25 RPM, installs the new package, and checks the launcher, compatibility identifiers and registration hooks. Use a fresh copy of the source ZIP in a new directory for each build.

## Publishing

Authenticate GitHub CLI as `newuser124531`. From the extracted source, run `python3 tools/apply-1.1.26.py --check /path/to/repo`, then build, run the SDK install check and curate the release. Apply the source without `--check` in a clean checkout at the published `v1.1.25` tag. Commit with the noreply identity `362872423+newuser124531@users.noreply.github.com`.

For this rename, change the existing GitHub repository’s name from `deejayfish` to `harbour-deejayd` after the local checks succeed. Its numeric GitHub ID is `1497065782`. Point the checkout’s remote to `https://github.com/newuser124531/harbour-deejayd.git`, tag `v1.1.26`, and push the commit and tag together. Then run `sh tools/publish-public-1.1.26-deejayd.sh /path/to/release-output`. The script creates a GitHub prerelease for Harpoon.

See [Installation](INSTALLATION.md), [Dependencies](DEPENDENCIES.md) and [Maintenance](MAINTENANCE.md).
