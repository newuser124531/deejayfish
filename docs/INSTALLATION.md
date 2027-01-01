# Installation

## Requirements

Native ARM64 RPM targeting Sailfish OS 5.2.0.15 and Qt 5.6.3. A paid Deezer subscription is required for full music playback and offline listening.

## Switch from the old package

Close Deejay D and use Harpoon to uninstall `harbour-deejayfish`. Then remove the old app entry from Harpoon. Add `https://github.com/newuser124531/harbour-deejayd` and install `harbour-deejayd`. The two RPMs share a Sailjail identity and cannot be installed together.

The package switch keeps the same private data directory. Leave your account signed in and keep the app’s private files if you want to retain saved settings and downloads. The first launch reads the existing data when those files are present.

If a phone is still on 1.1.11, use the original package’s published update before removing it. That update handles the old RPM’s shutdown hook. [Previous package release](https://github.com/newuser124531/harbour-deejayd/releases/tag/v1.1.25)

## Install or update with Harpoon

1. Enable **Settings → Untrusted software**. Download the ARM64 RPM for your Sailfish version and open it to install Harpoon. [Latest Harpoon release](https://github.com/JuhaniLehtimaeki/Harpoon/releases/latest)
2. Pull down in Harpoon and choose **Add app**. Enter `https://github.com/newuser124531/harbour-deejayd`.
3. For a prerelease, enable **Include prereleases** in the app’s Harpoon settings and refresh the entry.
4. Choose **Install**. Future releases with package ID `harbour-deejayd` use **Update** in this entry.

## Install directly from GitHub

1. Download the `harbour-deejayd` ARM64 RPM and `SHA256SUMS` from the same release. Compare the RPM’s SHA-256 checksum with the matching filename in the manifest. [Newuser Deejay D releases](https://github.com/newuser124531/harbour-deejayd/releases)
2. Enable **Settings → Untrusted software**. Open the verified RPM from your browser’s downloads or **Settings → Transfers** and confirm installation.

## Verify the launcher and links

Open **Deejay D** from the Sailfish launcher and verify the account, preferences and saved tracks. Then close the app, open a Deezer link from Messages and select **Deejay D** in the chooser. Try a direct song link and a short share link. The package registers these links at installation and at Sailfish login.

For phones that tested the old 1.1.4 or 1.1.5 generic browser handler, `tools/retire-link-chooser.sh` remains available to restore a saved browser default. [Previous installation instructions](https://github.com/newuser124531/harbour-deejayd/blob/v1.1.25/docs/INSTALLATION.md)
