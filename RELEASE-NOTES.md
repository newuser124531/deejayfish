# DeejayFish 1.1.6

- Register only the main DeejayFish launcher for supported Deezer hosts and the Deezer URL scheme; remove the two obsolete generic browser choosers.
- During SSH deployment, restore browser defaults left by earlier test builds before upgrading. Validated legacy restore records are retired without altering unrelated browser choices.
- Simplify Settings → Link handling to Open a Deezer link and Open copied link.
- Expand every translated locale to the same 229-entry interface catalogue, including Euskara. Localise additional library, settings, playback, queue and link controls; advanced dialogs and engine/service messages still have English fallback.
- Retain the 47-language selector, Songs collection label, and the single clear-local-history action under Privacy and local data.

Close the app before updating. If either generic chooser was enabled in an earlier test build, use the migration in the source archive before installing the RPM. See [installation](docs/INSTALLATION.md), [language coverage](docs/LANGUAGES.md) and [compatibility](docs/COMPATIBILITY.md). Native link dispatch and live redirects require device testing. Existing accounts, library, encrypted downloads and offline authorisation rules are retained.
