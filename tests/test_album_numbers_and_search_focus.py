"""Presentation/focus contracts; real keyboard and visuals require a Jolla."""
from pathlib import Path
import unittest
ROOT=Path(__file__).resolve().parents[1]
class AlbumNumbersAndSearchFocus(unittest.TestCase):
    def test_numbered_album_rows(self):
        q=(ROOT/'qml/pages/BrowsePage.qml').read_text()
        self.assertIn('page.albumSequence && entry.type==="track"',q)
        self.assertIn('Browse.albumTrackPositions(tracks,',q)
        self.assertIn('page.albumPositions[entry.trackIndex]',q)
        self.assertIn('itemDelegate.albumPosition>0?String(itemDelegate.albumPosition)+".":"—"',q)
        self.assertIn('visible: !itemDelegate.isSection && !itemDelegate.simpleRow',q)
        self.assertIn('itemDelegate.numberedTrack?albumNumber.right:itemDelegate.episodeRow?episodeBadge.right:art.right',q)
    def test_fixed_search_fields_and_result_scopes(self):
        for name in ('BrowsePage.qml','RadioPage.qml'):
            q=(ROOT/'qml/pages'/name).read_text()
            self.assertIn('autoScrollEnabled: false; canHide: false',q)
            self.assertIn('FocusScope {',q)
            self.assertIn('focus: false',q)
            self.assertIn('search.activeFocus',q)
            self.assertIn('search.forceActiveFocus()',q)
            self.assertIn('page.status===PageStatus.Active',q)
        q=(ROOT/'qml/pages/BrowsePage.qml').read_text()
        self.assertIn('enabled: !page.searchMode || !page.loading',q)
        self.assertIn('if(searchMode&&loading)return;',q)
        self.assertIn('if(rows.length)rows=[];',q)
        self.assertNotIn('clearResults()',q.split('requestQuery=q;',1)[1].split('requestToken=engine.request',1)[0])
