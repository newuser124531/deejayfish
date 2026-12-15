# Installation

## Requirements

Native ARM64 RPM targeting Sailfish OS 5.2.0.15 and Qt 5.6.3. A paid Deezer subscription is required for full music playback and offline listening.

## Install or update

1. Download the verified `harbour-deejayfish` RPM from the private release, or build it using [Building](BUILDING.md). Verify its checksum.
2. Finish or pause transfers, disconnect Cast and close the application completely. Do not sign out or clear storage to upgrade. Install with `devel-su rpm -Uvh /path/to/package.rpm` or use `sh deploy.sh --resume defaultuser@PHONE_ADDRESS` for an inspected local build. The RPM refuses updates while the application is running. Do not use `--nodeps` or force installation.
3. Open DeejayFish and verify the account, preferences and saved-track counts. The application preserves the private data namespace across updates. Never run another client against the same private storage; an exclusive engine lock prevents concurrent engine access. If another package using that namespace is installed, close and remove it before installation, without clearing private data.
4. If retained data is not visible, stop and inspect before signing in to a different account or deleting files.

## Harpoon

Use a repository-scoped read-only fine-grained token for `newuser124531/deejayfish` (Contents and Metadata: read-only). Keep prereleases disabled. Add `https://github.com/newuser124531/deejayfish`, refresh and install updates. Do not make the repository public or put tokens in URLs.
