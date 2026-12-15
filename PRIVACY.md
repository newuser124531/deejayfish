# Privacy

DeejayFish adds no analytics SDK, advertising service or independent telemetry endpoint. This is a source-review statement, not a completed network audit.

## Private device data

The Qt and Sailjail storage identities are `org.opendeezer.sailfish` / `OpenDeezer`. Session credentials, saved tracks, queues, preferences, library snapshots, listening history, artwork and account metadata remain in private application storage. An exclusive engine lock prevents simultaneous engine access to the same private storage. File creation uses restrictive permissions; metadata is not additionally encrypted.

The primary credential stays in the root private directory. Linked profiles use their own account-bound data directories, with the selected profile context held in memory and a private selection record. Text, icon, density and plain-background preferences are device-wide. Sign-out removes the shared credential and revokes offline access, not the retained library; only the same verified account can unlock it. This is not cryptographic erasure or remote revocation of all service sessions.

Saved audio retains service encryption. The local main-profile verification receipt is valid for up to 30 days; linked profile cold starts require online verification. Sharing copies a public Deezer URL. No saved audio export is provided. Privileged filesystem access and audio recording are outside the app's control.

## Local listening history

Settings → Privacy can disable recording new local history for the active profile or clear the existing local history after confirmation. Turning recording off does not erase existing history. Clearing the history does not erase account-side listening history, queues, downloads, or other device metadata; it suppresses immediate re-recording of the current song. These settings do not prevent service-side processing.

## Connections

| Destination | Purpose |
| --- | --- |
| Deezer account and service | Private sign-in, account verification, libraries, recommendations, catalogue and media |
| Deezer/CDN | Audio and artwork |
| Selected radio broadcaster | Live streams; redirects may occur; no Deezer credential is deliberately attached |
| Selected local receiver | Optional, temporary, receiver-restricted HTTP casting; local audio traffic is not encrypted |

The login WebView uses approved Deezer origins and accepts only a scoped session credential. It is not a complete network firewall. Service telemetry and processing are governed by the respective providers. Normal online album catalogue requests use fixed Deezer REST endpoints without the shared session credential; offline album browsing makes no completeness scans.

Build-time requests retrieve pinned upstream code, Go compiler and modules, vulnerability data and Jolla SDK packages. These are developer operations rather than application telemetry.

Do not publish credentials, raw cookies, signed media URLs, private application directories or identifiable family screenshots. Review diagnostic output before sharing. For security scope and limitations, see [Security](SECURITY.md).
