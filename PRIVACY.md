# Privacy

Newuser Deejay D adds no analytics SDK, advertising service or independent telemetry endpoint. This is a source-review statement, not a completed network audit.

## Private device data

The Qt and Sailjail storage identities are `org.opendeezer.sailfish` / `OpenDeezer`. Session credentials, saved-track records, queues, preferences, library snapshots, listening history, artwork and account metadata remain in private application storage. An exclusive engine lock prevents simultaneous engine access to the same private storage. File creation uses restrictive permissions; metadata is not additionally encrypted.

The primary credential stays in the root private directory. Linked profiles use their own account-bound data directories, with the selected profile context held in memory and a private selection record. Text, icon, density and plain-background preferences are device-wide. Sign-out removes the shared credential and revokes offline access, not the retained library; only the same verified account can unlock it. This is not cryptographic erasure or remote revocation of all service sessions.

Saved audio retains service encryption. When microSD is selected, encrypted audio and its cache index are placed in a profile-specific directory on that card. The index includes media identifiers, sizes and formats. Credentials, settings and personal library records stay in the phone’s private application storage. The local main-profile verification receipt is valid for up to 30 days; linked profile cold starts require online verification. Sharing copies a public Deezer URL. No saved audio export is provided. Privileged filesystem access and audio recording are outside the app's control.

## Privacy and local data

Settings → Privacy and local data → Clear local history removes the active profile's local listening history after confirmation. It suppresses immediate re-recording of the current song. It does not clear Deezer's server-side history, queues, downloads, library metadata, or other profiles' data. Ordinary playback metadata remains available on the app cover and native media controls. An earlier profile preference disabling local history recording is still honoured; no new history visibility or recording controls are exposed.

## Connections

| Destination | Purpose |
| --- | --- |
| Deezer account and service | Private sign-in, account verification, libraries, recommendations, catalogue and media |
| Deezer/CDN | Audio and artwork |
| Recognised Deezer share-link hosts | Short-link expansion when you open a share in Newuser Deejay D. These requests carry no account cookies or credentials. |
| Selected radio broadcaster | Live streams; redirects may occur; no Deezer credential is deliberately attached |
| Selected local receiver | Optional, temporary, receiver-restricted HTTP casting; local audio traffic is not encrypted |

The login WebView uses approved Deezer origins and accepts only a scoped session credential. It is not a complete network firewall. Service telemetry and processing are governed by the respective providers. Normal online album catalogue requests use fixed Deezer REST endpoints without the shared session credential; offline album browsing makes no completeness scans.

Build-time requests retrieve pinned upstream code, Go compiler and modules, vulnerability data and Jolla SDK packages. These are developer operations rather than application telemetry.

Do not publish credentials, raw cookies, signed media URLs, private application directories or identifiable family screenshots. Review diagnostic output before sharing. For security scope and limitations, see [Security](SECURITY.md).

## External links

The main application registers for explicit Deezer host associations and the Deezer URL scheme, not ordinary web links. Recognised media links are canonicalised and query strings and fragments removed. Short-link expansion uses an isolated network manager, rejects unrelated hosts, non-HTTPS redirects and unexpected ports, and limits redirect count and request time. URLs are not deliberately logged or added to local listening history by link handling. The share service necessarily receives the requested short-link token and ordinary connection metadata. The migration tool restores only obsolete test-build chooser defaults and does not change independently selected browser preferences. Browser history and direct Android dispatch are outside the app's control.
