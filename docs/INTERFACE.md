# Interface conventions

## Typography

Use native Silica theme sizes and the global text preference. Primary text in song lists (including Search and Home history) uses `Theme.fontSizeMedium`; artist metadata uses `Theme.fontSizeSmall`; durations use `Theme.fontSizeExtraSmall`. Album tracks omit an identical album-artist subtitle, while differing artists remain visible. The track number and duration stay aligned with the first title baseline. Podcast episode titles retain the smaller size and microphone indicator.

Artwork shelves and album grids use Small titles and Extra Small secondary text; artist shelves omit redundant subtitles. The compact Home tiles use Small labels to accommodate translated text. Detail titles use Large. Settings navigation uses Medium. Section headings and controls follow the shared components and native Silica conventions.

Density affects padding and minimum row heights independently of text scaling. Rows expand to fit wrapped titles, large text and meaningful touch targets. Avoid manually scrolling after a page has appeared and avoid fixed-height gaps between sections.

## Personal Home shelves

`HomePage.qml` loads verified profile snapshots for albums, playlists and artists, then refreshes them one at a time while Home is active and idle. Leaving Home stops the scheduling timer. A failed refresh leaves the last snapshot intact; disconnect clears all shelf models and outstanding tokens. Cached data comes through the existing account-scoped library API, not a new storage location.

`BrowseModel.homeShelf` selects up to 12 unique saved items. Up to four come from recent playback, four from recent additions, and the remaining slots from a daily seeded shuffle. Missing dates use service library order. Only saved items are eligible; history identifies artists, albums and originating playlists without an extra metadata request. The same `HomeShelf.qml` component renders each horizontal list. The bounded card models are compared before replacement to avoid unnecessary delegate recreation. Disabling or clearing local history reduces the recent-playback contribution.

## Review

Use the shared components instead of per-page font overrides. Check long names, multiple credited artists, the three density settings, larger text, both ambience and plain backgrounds, language changes and narrow screens. Record actual device results using [the acceptance checklist](../tests/DEVICE-TESTS.md).
