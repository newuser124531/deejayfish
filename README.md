<p align="center"><img src="icons/172x172/harbour-deejayfish.png" width="116" alt="DeejayFish icon"></p>

# DeejayFish

**Native music streaming for Sailfish OS.**

A native Silica music client with a personal library, encrypted offline listening and linked Family profiles. Built on OpenDeezer. Version 1.1.1 is intended for private use.

DeejayFish is an independent, unofficial Deezer client for Sailfish OS, designed to provide native music listening similar to Deezer's official mobile applications.

An active Deezer subscription is required for full music playback and offline listening. Saved music is retained in an encrypted application cache and cannot be exported through the application. No music is supplied or distributed with DeejayFish.

DeejayFish is not affiliated with, endorsed by or authorised by Deezer. Use is subject to applicable law and Deezer's terms of service. All trademarks and media rights belong to their respective owners.

## Screenshots

Current device captures are pending. The slots below will be replaced with real screenshots of DeejayFish 1.1.1, not mock-ups.

| Home | Now playing | Discover |
| :---: | :---: | :---: |
| Screenshot pending | Screenshot pending | Screenshot pending |
| Album | Search | Queue |
| Screenshot pending | Screenshot pending | Screenshot pending |

See the [screenshot checklist](docs/SCREENSHOTS.md).

## Features

- Music, albums, artists, favourites, playlists, Flow and discovery; podcasts and live radio where supported.
- Queue editing, shuffle, repeat, lyrics where available, gapless playback, sleep timer and system media controls.
- Encrypted offline listening with a persistent, sequential download queue, per-track retry and storage management.
- Linked Family profile switching with separate libraries and caches; retained downloads when switching or signing out.
- Native Sailfish ambience or plain background; independent text, icon and spacing preferences.
- Scrollable personal album and playlist shelves; primary interface in [18 languages](docs/LANGUAGES.md).
- Experimental Chromecast and DLNA for online playback on compatible receivers.

## Install

For Sailfish OS 5.2 ARM64, install the `harbour-deejayfish` RPM from the [private releases](https://github.com/newuser124531/deejayfish/releases). An authorised GitHub account or repository-scoped read-only token is required. See [installation and updates](docs/INSTALLATION.md). Close DeejayFish before installing an update.

## Documentation

| Use | Develop and maintain |
| --- | --- |
| [Installation](docs/INSTALLATION.md) | [Building](docs/BUILDING.md) |
| [User guide](docs/USER-GUIDE.md) | [Architecture](docs/ARCHITECTURE.md) |
| [Compatibility](docs/COMPATIBILITY.md) | [Maintenance](docs/MAINTENANCE.md) |
| [Privacy](PRIVACY.md) | [Security](SECURITY.md) |

## Credits and licence

Thanks to [OpenDeezer](https://github.com/Cycl0o0/OpenDeezer) and its contributors, and to the Sailfish OS community. DeejayFish extends the pinned OpenDeezer engine with a native frontend. [AGPL-3.0](LICENSE) and [MIT bootstrap](LICENSE.bootstrap); see [third-party notices](THIRD-PARTY-NOTICES.md).
