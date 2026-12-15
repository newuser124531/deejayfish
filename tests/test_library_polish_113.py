"""Regression checks for the shared typography and saved-artist presentation."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]

class LibraryPolishTests(unittest.TestCase):
    def test_library_labels_and_artist_shelf(self):
        home = (ROOT / 'qml/pages/HomePage.qml').read_text()
        self.assertIn('k:"favorites",t:"Songs in library"', home)
        downloads = next(line for line in home.splitlines() if 'LibraryTile {' in line and '"Downloads"' in line)
        self.assertNotIn('subtitle:', downloads)
        shelf = next(line for line in home.splitlines() if '"Saved artists"' in line)
        for term in ('type: "artist"', 'showSubtitle: false', 'home.artistShelf', 'home.openSaved("artist",item)', 'home.browse("profileArtists","Artists","")'):
            self.assertIn(term, shelf)
        self.assertIn('engine.cachedLibrary("profileArtists")', home)
        self.assertIn('artistToken = engine.requestLibrary("profileArtists", forceShelfRefresh)', home)

    def test_shared_track_typography(self):
        browse = (ROOT / 'qml/pages/BrowsePage.qml').read_text()
        title = next(line for line in browse.splitlines() if 'id: trackTitle;' in line)
        artist = next(line for line in browse.splitlines() if 'id: artistSubtitle;' in line)
        self.assertIn('(itemDelegate.episodeRow?Theme.fontSizeSmall:Theme.fontSizeMedium)*engine.uiTextScale', title)
        self.assertIn('font.pixelSize: Theme.fontSizeSmall*engine.uiTextScale', artist)
        self.assertNotIn('numberedTrack?Theme.fontSize', artist)
        home = (ROOT / 'qml/pages/HomePage.qml').read_text().split('id: recentWords;', 1)[1]
        self.assertIn('Theme.fontSizeMedium*engine.uiTextScale', home)
        self.assertIn('Theme.fontSizeSmall*engine.uiTextScale', home)
        self.assertIn('Theme.fontSizeExtraSmall*engine.uiTextScale', (ROOT / 'qml/components/HomeShelf.qml').read_text())

if __name__ == '__main__':
    unittest.main()
