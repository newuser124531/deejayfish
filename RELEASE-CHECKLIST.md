# Release acceptance — 1.1.26

- [ ] Exact source archive and checksums verified.
- [ ] Host regression suite passed; record skips and limitations.
- [ ] ARM64 build, module verification, `go vet`, vulnerability scan and RPM inspection succeeded; no phone-side Python dependency.
- [ ] The disposable SDK checks the package conflict, removes the published 1.1.25 RPM, installs 1.1.26, and verifies the launcher, the preserved D-Bus endpoint and the chooser registration and removal hooks.
- [ ] Move existing downloads to ext4 microSD and back. Check an interrupted move, card removal and reconnect, and isolation between profiles.
- [ ] On Jolla, check pause and resume after idle and after Bluetooth output changes.
- [ ] Installation or update preserves profile libraries, preferences and saved music.
- [ ] Playback, queues, offline access, automatic profile switching and sign-out smoke-tested.
- [ ] Switch from Wi-Fi to mobile data while playing and during startup. Check Next, artwork, closing and relaunching.
- [ ] Light/dark ambience, plain background, compact/comfortable spacing, small/large text, keyboard and album layouts checked on phone.
- [ ] Open all saved collections from Home; check initial scroll position, cached and cold load, filtering and return position.
- [ ] Verify all three saved shelves, consistent track typography, shelf spacing, album numbers, podcast icons, language ordering and expanded catalogue, privacy history controls and canonical links.
- [ ] Test a single **Deejay D** chooser entry on a fresh install with Android Deezer present. Open direct and short links from cold start and while the app is running. Verify browser defaults, ordinary sites and TubeFish separately.
- [ ] Privacy and local data icon, confirmation, profile-specific history clearing and unaffected saved music verified.
- [ ] Compare idle and active-browsing device metrics; record measured latency rather than assuming improvement.
- [ ] Screenshot gallery checked for current interface labels, accurate captions and account redactions.
- [ ] Scoped device security audit repeated; record unresolved findings.
- [ ] Public prerelease and Harpoon clean install verified. Check the GitHub and Harpoon description. Confirm there is one app-grid icon labelled **Deejay D** with the vinyl-record artwork after upgrade and after the next Sailfish login.

Host validation is recorded separately. A checked release does not constitute a legal or security certification.
