# Compatibility and limitations

- Target: Sailfish OS 5.2.0.15 ARM64, Qt 5.6.3. Verify the audited build and device behaviour for each release.
- Unofficial service interfaces can change. Subscription, region and service entitlements determine content availability. Third-party identity providers are unsupported by the restricted sign-in flow.
- Offline access is a local 30-day verification policy for the main profile, not an official Deezer licence. Sign-out locks retained content; linked cold starts require online verification. Linked profiles block explicit/unknown music and disable podcast and radio playback. This is not comprehensive parental control.
- Download failures are retained for manual retry; interrupted tracks restart. Album numbering depends on cached original sequences. Queue edits preserve the current occurrence; shuffle must be off. Native queue/index updates are not atomic.
- Casting is experimental and needs online verification; physical receiver compatibility is unverified. Online casting of saved tracks uses a fresh stream, not a decrypted local file export. Radio URL redirects and Wi-Fi guards have limitations.
- Link handling accepts supported Deezer media URLs through explicit native host associations, without registering as a generic HTTP/HTTPS browser. Short links must resolve via approved HTTPS redirects; browser-only or unsupported redirects fall back to the browser. Native associations, D-Bus delivery and live redirects require device testing. Android and browser-internal navigation can bypass native dispatch. Local privacy controls do not clear Deezer account history or prevent service-side processing.
- Theme variants, icon names, sizing, cutouts, and keyboard focus require real Silica testing. Plain mode applies to ordinary pages; system dialogs and the login WebView retain their platform appearance.
- Primary interface localisation covers navigation, common actions and appearance settings. Some advanced dialogs, dynamic counts and service errors remain in English; native system controls follow the system locale. Translations and glyph availability need native-speaker and device review.
- Performance changes reduce repeat work at source level. Actual collection-load time, frame responsiveness and memory usage require device measurements; use the supplied read-only metrics script.
- No complete native SBOM, security certification or trademark clearance. Host checks and scoped device audits do not establish complete runtime or network isolation. SDK package-signing key warnings and native dependency review remain outstanding.

See [Security](../SECURITY.md) and [Dependencies](DEPENDENCIES.md) for verification scope and outstanding limitations.
