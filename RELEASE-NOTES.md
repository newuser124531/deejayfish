# DeejayFish 1.1.11

This update smooths the transition between songs. Gapless playback fills the end of the current output buffer from the next track when it is ready. The player discards stale preloads and uses a brief fade when playback needs to pause between tracks.

The RPM ships the Deezer link handler and registers it with the Sailfish chooser. Cache refresh and chooser commands now have portable time limits and keep subprocess output separate from the install session.

Close DeejayFish before upgrading. [Installation](https://github.com/newuser124531/deejayfish/blob/v1.1.11/docs/INSTALLATION.md) · [Device tests](https://github.com/newuser124531/deejayfish/blob/v1.1.11/tests/DEVICE-TESTS.md)
