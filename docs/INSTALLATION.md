# Installation

## Requirements

Native ARM64 RPM targeting Sailfish OS 5.2.0.15 and Qt 5.6.3. A paid Deezer subscription is required for full music playback and offline listening.

## Install or update with Harpoon

1. Enable **Settings → Untrusted software**. Download the ARM64 RPM for your Sailfish version and open it to install Harpoon. [Latest Harpoon release](https://github.com/JuhaniLehtimaeki/Harpoon/releases/latest)
2. Pull down in Harpoon and choose **Add app**. Enter `https://github.com/newuser124531/deejayfish`. The release description begins with **Unofficial Deezer client for Sailfish OS**.
3. Choose **Install**. To upgrade from DeejayFish, close the app and choose **Update** in your existing entry.
4. For a prerelease, turn on **Include prereleases** in the app’s Harpoon settings, refresh the entry, then choose **Update** or **Install**.

## Install directly from GitHub

1. Download the `harbour-deejayfish` ARM64 RPM and `SHA256SUMS`. Compare the RPM’s SHA-256 checksum with the matching filename in the manifest. [Latest Newuser Deejay D release](https://github.com/newuser124531/deejayfish/releases/latest)
2. Enable **Settings → Untrusted software**. Open the verified RPM from your browser’s downloads or **Settings → Transfers** and confirm installation. From a developer terminal, use `devel-su rpm -Uvh /path/to/package.rpm`.
3. For a local build, follow [Building and publishing](BUILDING.md). Use `sh deploy.sh --resume defaultuser@PHONE_ADDRESS` to transfer and install an inspected build over SSH.

## Before and after updating

Finish or pause transfers, disconnect Cast and close the application before updating. Keep your account signed in and retain the app’s private storage. The RPM refuses to update while the application is running.

Open **Deejay D** from the Sailfish launcher and verify the account, preferences and saved tracks. The update uses the existing `harbour-deejayfish` package ID and private data namespace. If your data is missing, stop and inspect before signing in with a different account or clearing files. The app holds an exclusive lock on its private storage.

The RPM registers the app as a handler for Deezer links at installation and at Sailfish login. From Messages, select **Deejay D** in the Open link chooser. Version 1.1.10 removed an old user launcher symlink that could give DeejayFish a second app-grid icon.

When upgrading from 1.1.11, the RPM starts a short-lived migration helper if RPM is removing 1.1.11. The helper can release the stalled cache watchdog on kernels with process-descriptor signalling (Linux 5.1 or later, or a backport). For devices that lack that support, the supplied deploy script can migrate the older package.

If an SSH transfer stalls, the deployment script retries over a fresh connection and checks the uploaded RPM before installation. Run the same script with `--resume` from the build directory to retry an inspected build. The install terminal prints a confirmation when developer authentication succeeds and RPM starts.

## Migration from 1.1.4 or 1.1.5 test builds

Before installing 1.1.10 over a test build that registered a generic browser chooser, run the source archive's `tools/retire-link-chooser.sh` as the ordinary phone user. The supplied `deploy.sh` does this automatically. For manual RPM or Harpoon installation, from the extracted source on the computer run:

```sh
ssh defaultuser@PHONE_ADDRESS 'sh -s' < tools/retire-link-chooser.sh
```

This restores only obsolete DeejayFish browser-default entries, preserves unrelated defaults, and validates the old private restore records. If migration refuses an unknown record, inspect it rather than deleting settings blindly. No new chooser setup is required.
