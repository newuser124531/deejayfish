# Installation

## Requirements

Native ARM64 RPM targeting Sailfish OS 5.2.0.15 and Qt 5.6.3. A paid Deezer subscription is required for full music playback and offline listening.

## Install or update

1. Download the verified `harbour-deejayfish` RPM from the [GitHub release](https://github.com/newuser124531/deejayfish/releases/latest), or build it using [Building](BUILDING.md). Verify its checksum.
2. Finish or pause transfers, disconnect Cast and close the application completely. Do not sign out or clear storage to upgrade. Install with `devel-su rpm -Uvh /path/to/package.rpm` or use `sh deploy.sh --resume defaultuser@PHONE_ADDRESS` for an inspected local build. The RPM refuses updates while the application is running. Do not use `--nodeps` or force installation.
3. Open DeejayFish for Deezer and verify the account, preferences and saved-track counts. The application preserves the private data namespace across updates. Never run another client against the same private storage; an exclusive engine lock prevents concurrent engine access. If another package using that namespace is installed, close and remove it before installation, without clearing private data.
4. If retained data is not visible, stop and inspect before signing in to a different account or deleting files.

The RPM registers DeejayFish for Deezer as a handler for Deezer links in the active Sailfish session at installation and at Sailfish login. Upgrading to 1.1.10 removes the old user launcher symlink that could give DeejayFish a second app-grid icon. From Messages, select **DeejayFish for Deezer** in the Open link chooser.

To update through Harpoon, close DeejayFish, refresh the existing repository entry and select **Update**. When upgrading from 1.1.11, the RPM starts a short-lived migration helper if RPM is removing 1.1.11. The helper can release the stalled cache watchdog on kernels with process-descriptor signalling (Linux 5.1 or later, or a backport). For devices that lack that support, the supplied deploy script can migrate the older package.

If an SSH transfer stalls, the deployment script retries over a fresh connection and checks the uploaded RPM before installation. Run the same script with `--resume` from the build directory to retry an inspected build. The install terminal prints a confirmation when developer authentication succeeds and RPM starts.

## Migration from 1.1.4 or 1.1.5 test builds

Before installing 1.1.10 over a test build that registered a generic browser chooser, run the source archive's `tools/retire-link-chooser.sh` as the ordinary phone user. The supplied `deploy.sh` does this automatically. For manual RPM or Harpoon installation, from the extracted source on the computer run:

```sh
ssh defaultuser@PHONE_ADDRESS 'sh -s' < tools/retire-link-chooser.sh
```

This restores only obsolete DeejayFish browser-default entries, preserves unrelated defaults, and validates the old private restore records. If migration refuses an unknown record, inspect it rather than deleting settings blindly. No new chooser setup is required.

## Harpoon

Add the public repository `https://github.com/newuser124531/deejayfish` to Harpoon, refresh and install the latest ARM64 RPM. A repository token is optional for public releases.
