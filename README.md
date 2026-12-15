<p align="center"><img src="icons/172x172/harbour-deejayfish.png" width="116" alt="DeejayFish icon"></p>

# DeejayFish

**Native music streaming for Sailfish OS.**

DeejayFish is an independent, unofficial Deezer client built with Sailfish Silica and the OpenDeezer engine. It brings music discovery, personal libraries, playback and encrypted offline listening together in a native interface.

## Features

- Music discovery, Flow, charts, search, saved songs, albums, artists and playlists; podcasts and live radio where supported.
- Personal Home shelves with recently played, recently added and daily rotating selections.
- Queue editing, shuffle, repeat, lyrics where available, gapless playback, sleep timer and system media controls.
- Encrypted offline listening, persistent download queue, individual retries and storage management.
- Linked Family profiles with separate libraries and caches, and downloads retained on sign-out.
- Sailfish ambience or plain background, independent text, icon and density settings, and [47 interface languages (partial translations)](docs/LANGUAGES.md).
- Deezer-only native link associations with browser fallback, local listening-history clearing and experimental Chromecast and DLNA for online playback.

## Installation

The target is Sailfish OS 5.2 ARM64. Install the `harbour-deejayfish` RPM from [Releases](https://github.com/newuser124531/deejayfish/releases) using an authorised GitHub account or repository-scoped read-only token. Close the application before updating. See the [installation guide](docs/INSTALLATION.md) and [compatibility notes](docs/COMPATIBILITY.md).

## Screenshots

Device screenshots for the current interface are being collected. See the [capture checklist](docs/SCREENSHOTS.md).

## Documentation

| Using DeejayFish | Development and maintenance |
| --- | --- |
| [Installation and updates](docs/INSTALLATION.md) | [Build and publish](docs/BUILDING.md) |
| [User guide](docs/USER-GUIDE.md) | [Architecture](docs/ARCHITECTURE.md) |
| [Interface languages](docs/LANGUAGES.md) | [Interface conventions](docs/INTERFACE.md) |
| [Compatibility and limitations](docs/COMPATIBILITY.md) | [Dependencies](docs/DEPENDENCIES.md) |
| [Privacy](PRIVACY.md) | [Security](SECURITY.md) |
| [Changelog](CHANGELOG.md) | [Maintenance](docs/MAINTENANCE.md) · [Contributing](CONTRIBUTING.md) |

## Service and rights

DeejayFish is designed to provide native music listening similar to Deezer's official mobile applications. An active Deezer subscription is required for full music playback and offline listening. Saved music is retained in an encrypted application cache and cannot be exported through the application. No music is supplied or distributed with DeejayFish.

DeejayFish is not affiliated with, endorsed by or authorised by Deezer. Use is subject to applicable law and Deezer's terms of service. All trademarks and media rights belong to their respective owners.

## Credits and licence

Thanks to [OpenDeezer](https://github.com/Cycl0o0/OpenDeezer), its contributors and the Sailfish OS community. DeejayFish extends the pinned OpenDeezer engine with a native frontend. Licensed under [AGPL-3.0](LICENSE), with an [MIT bootstrap component](LICENSE.bootstrap). See [third-party notices](THIRD-PARTY-NOTICES.md).
