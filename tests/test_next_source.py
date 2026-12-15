from pathlib import Path
import unittest
ROOT = Path(__file__).resolve().parents[1]
class NextFeatureContracts(unittest.TestCase):
    def test_build_includes_next_tests(self):
        build=(ROOT/'tools/build-core.sh').read_text()
        for path in ('next_features.go','next_features_test.go'):
            self.assertTrue((ROOT/'engine-extension'/path).is_file())
            self.assertIn(path,build)
    def test_new_request_routes(self):
        cpp=(ROOT/'src/engine.cpp').read_text()
        go=(ROOT/'engine-extension/pipe_features.go').read_text()
        for kind in ('artistTours','albumCredits','flowConfigs','madeForMe','flowConfig','smartTracklist','syncedLyrics','playlistDetails'):
            self.assertIn('kind=="'+kind+'"',cpp)
            self.assertIn('"'+kind+'"',go)
    def test_playlist_edit_requires_identity_and_order(self):
        go=(ROOT/'engine-extension/next_features.go').read_text()
        self.assertIn('details["owned"] != true',go)
        self.assertIn('details["complete"] != true',go)
        self.assertIn('sfNextMoveAnchor',go)
        self.assertIn('moveStatus"] != true',go)
        self.assertIn('k != expected[i]',go)
    def test_explicit_download_removal_excludes_future_updates(self):
        cpp=(ROOT/'src/engine.cpp').read_text()
        self.assertIn('downloadExclusions_.append(id)',cpp)
        self.assertIn('downloadExclusions_.contains(idOf(t))',cpp)
        self.assertIn('downloadExclusions_.removeAll(idOf(t))',cpp)
    def test_new_pages_exist(self):
        for page in ('DiscoverPage','PlaylistManagerPage','SleepPage','PinsPage'):
            self.assertTrue((ROOT/'qml/pages'/f'{page}.qml').is_file())
    def test_artist_layout_order(self):
        js=(ROOT/'qml/components/BrowseModel.js').read_text()
        start=js.index('if(kind==="artist") return')
        layout=js[start:js.index('\n',start)]
        self.assertLess(layout.index('label:"Albums"'),layout.index('label:"Related artists"'))
