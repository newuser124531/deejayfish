# Building and publishing

## Requirements

Use the existing ARM64 Sailfish builder image `sha256:3238a8434d0c678a3865ea38f2e55c78cca1d86e8deb9a07c0603cb314787008` (`ghcr.io/sailfishos-open/docker-sailfishos-builder-aarch64:5.2.0.15`). Docker Desktop, Python 3, Git, GitHub CLI and the standard macOS ZIP/checksum tools are required. Node and a C++ compiler enable additional host fixtures. Do not modify the original image. Build dependencies are installed in a disposable container from configured Jolla repositories.

The source ZIP and `SOURCE-SHA256SUMS` describe the exact release. `build.sh` uses `--rm --pull=never --platform linux/arm64`, runs host checks, builds the pinned engine and RPM, and records an inspection receipt. Go compiler and modules are pinned; `go mod verify`, `go vet` and source-mode `govulncheck` are required for the audited release. Do not disable the scan to publish. SDK RPM signing-key warnings remain a separate provenance issue.

```sh
OD_SECURITY_SCAN=1 sh build.sh
python3 tools/curate-release.py ~/Downloads/deejayfish-1.1.6.zip release-output
```

Curation validates the inspected RPM, source archive inventory, embedded source checksums and scan receipt, and creates the Go dependency inventory and provenance files. Never edit the source after manifest generation or reuse an old RPM for changed source. If a build fails, extract a fresh copy into a new directory.

## Private publishing

Authenticate GitHub CLI as `newuser124531`. Use the existing **private** `newuser124531/deejayfish` repository. From the extracted source, run `python3 tools/apply-1.1.6.py --check /path/to/repo`, then build and curate; run the same command without `--check` to apply the verified inventory on a clean main branch at `v1.1.3`. Commit with the noreply identity `362872423+newuser124531@users.noreply.github.com`, tag `v1.1.6`, push, and run `sh tools/publish-private-1.1.6-deejayfish.sh /path/to/release-output`. The publisher verifies owner, privacy, tag, source, checksums and audit receipt; it publishes a regular release. Never upload tokens, credentials or the phone cache.

See [Installation](INSTALLATION.md), [Dependencies](DEPENDENCIES.md) and [Maintenance](MAINTENANCE.md).
