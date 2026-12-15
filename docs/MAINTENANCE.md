# Maintenance

Keep the private repository and regular semantic-versioned releases. Preserve past release tags and their matching source archives. Each release has an immutable source inventory, audited native build, curated RPM and provenance checksums. Use the same author/committer noreply identity and the existing builder. Verify visibility before uploading. Do not edit a released tag or replace its RPM with one built from different source.

Update the changelog, current documentation and release acceptance checks with each change. Keep dependency pins and vulnerability checks current; do not bypass an audit failure. Preserve the AGPL, MIT bootstrap and upstream licence notices. Verify service compatibility before broadening access rules. Device results are recorded only after observed tests; host checks are not device acceptance.

Refresh device screenshots after material UI changes, following [SCREENSHOTS.md](SCREENSHOTS.md). Never commit credentials, offline cache, personal account identifiers or private diagnostics. The optional offline documentation reader is regenerated with `python3 tools/build-docs-reader.py ~/Downloads/DeejayFish-documentation.html` (BeautifulSoup and markdown-it-py).
