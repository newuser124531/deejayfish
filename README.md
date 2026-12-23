# DeejayFish

**Unofficial Deezer client for Sailfish OS**

DeejayFish brings your Deezer library and playback to the native Sailfish interface. It requires a valid paid Deezer subscription.

<p>
<a href="docs/screenshots/home.png"><img src="docs/screenshots/home.png" width="210" alt="Home with library shortcuts and saved albums"></a>
<a href="docs/screenshots/discover.png"><img src="docs/screenshots/discover.png" width="210" alt="Discover with Flow, moods and recommendations"></a>
<a href="docs/screenshots/album.png"><img src="docs/screenshots/album.png" width="210" alt="Album with numbered songs and playback controls"></a>
</p>

[Full screenshot gallery](docs/SCREENSHOTS.md)

## Features

- Browse saved songs, albums, artists and playlists. Search the Deezer catalogue or find songs by title, artist or album within a playlist.
- Listen to Flow, mixes, recommendations and supported podcasts and radio.
- See the actual playback order when shuffling. Manage the queue, use native media controls, and set a sleep timer. Gapless playback and lyrics are available where supported.
- Save music for offline listening on phone storage or a supported microSD card. Songs cannot be exported through the application.
- Open supported Deezer links in the app and switch between supported linked Family profiles.

## Installation

DeejayFish targets **Sailfish OS 5.2 on ARM64**. Close the app before updating.

**Harpoon**

1. Allow untrusted software in Sailfish settings, then install the appropriate ARM64 RPM for Harpoon. [Harpoon releases](https://github.com/JuhaniLehtimaeki/Harpoon/releases/latest)
2. In Harpoon, pull down and choose **Add app**. Paste `https://github.com/newuser124531/deejayfish`.
3. Open the DeejayFish entry and tap **Install** or **Update**.

**Direct from GitHub**

Download the `harbour-deejayfish` ARM64 RPM and `SHA256SUMS` from the latest release. Verify the RPM checksum, then open the RPM from your browser’s downloads or **Settings → Transfers** and confirm installation. [Latest DeejayFish release](https://github.com/newuser124531/deejayfish/releases/latest)

[Detailed installation and upgrade instructions](docs/INSTALLATION.md)

## Getting Started

Open DeejayFish and sign in under **Settings → Accounts and profiles**. Follow the illustrated guide to find music, manage the queue and save songs for offline listening. [Start here](START-HERE.md)

## Development and maintenance

I want to be transparent about my work on this app:

- I developed my contributions with AI assistance.
- I'm not a software developer by profession.
- I will maintain and update DeejayFish.

That disclosure applies to my contributions.

DeejayFish is provided as is, without warranty to the extent permitted by applicable law. See sections 15 and 16 for the warranty and liability terms. [AGPL-3.0 licence](LICENSE)

Deezer can change its services, so compatibility takes ongoing maintenance. Please report reproducible problems through GitHub Issues. [GitHub Issues](https://github.com/newuser124531/deejayfish/issues)

## Credits and licence

DeejayFish builds on OpenDeezer and uses Qt/QML and Sailfish Silica. Thanks to the OpenDeezer contributors and to solboki for the audio-idle contribution. [OpenDeezer](https://github.com/Cycl0o0/OpenDeezer) · [Audio-idle contribution](https://github.com/newuser124531/deejayfish/pull/1)

DeejayFish is an independent, unofficial and unendorsed project. Deezer provides the streaming service. Use is subject to Deezer’s applicable terms and licensing conditions and to applicable law. Trademarks and media rights belong to their respective owners. [Deezer terms and subscription conditions](https://www.deezer.com/legal/cgu) · [Deezer developer terms where applicable](https://developers.deezer.com/termsofuse)

The app’s source is licensed under AGPL-3.0-only. The bootstrap component is licensed under MIT. Third-party components retain their respective licences. [AGPL-3.0](LICENSE) · [MIT bootstrap licence](LICENSE.bootstrap) · [Third-party notices](THIRD-PARTY-NOTICES.md)

## Documentation

| Using DeejayFish | Developing DeejayFish |
| --- | --- |
| [Installation and updates](docs/INSTALLATION.md) | [Build and release](docs/BUILDING.md) |
| [User guide](docs/USER-GUIDE.md) | [Architecture](docs/ARCHITECTURE.md) |
| [Screenshots](docs/SCREENSHOTS.md) | [Maintenance](docs/MAINTENANCE.md) |
| [Language coverage](docs/LANGUAGES.md) | [Dependencies](docs/DEPENDENCIES.md) |
| [Compatibility](docs/COMPATIBILITY.md) | [Contributing](CONTRIBUTING.md) |
| [Privacy](PRIVACY.md) | [Security](SECURITY.md) |

[Changelog](CHANGELOG.md) · [Third-party notices](THIRD-PARTY-NOTICES.md)
