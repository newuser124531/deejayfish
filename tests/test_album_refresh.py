"""Local offline album browsing after removal of completeness checks."""
from pathlib import Path
from source_contract import verify
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]

class AlbumRefreshTests(unittest.TestCase):
    @unittest.skipUnless(shutil.which('node'), 'Node unavailable')
    def test_actual_offline_page_handlers(self):
        subprocess.run(['node', str(ROOT/'tests/test_album_refresh.js')], check=True)

    def test_no_completeness_controls_or_scan_scheduler(self):
        qml = '\n'.join(p.read_text() for p in (ROOT/'qml').rglob('*.qml'))
        model = (ROOT/'qml/components/BrowseModel.js').read_text()
        for token in ('completeAlbumsOnly','Fully downloaded only','checkingAlbums','startAlbumCheck','nextAlbumCheck','albumCheckTimer','albumCheckToken','offlineAlbumCatalog"','offlineTrackAlbum"','expectedCount','Check missing album details','Refresh all album details','Refresh album details','Stop checking'):
            self.assertNotIn(token, qml+'\n'+model)
        self.assertIn('Browse.offlineRows(tracks,category,localFilter)',qml)
        self.assertIn('Browse.offlineTracks(engine.offline,argument,engine.offlineAlbumCatalogs)',qml)

    def test_engine_and_catalogue_storage_unchanged(self):
        verify(self, ("engine-extension/", "src/"), ("tools/build-core.sh", "tools/upgrade-go-deps.sh", "build.sh", "harbour-deejayfish.desktop"))
