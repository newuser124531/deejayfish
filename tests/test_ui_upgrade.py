from pathlib import Path
import re
import shutil
import subprocess
import unittest
ROOT=Path(__file__).resolve().parents[1]
class UpgradeTests(unittest.TestCase):
    def test_metadata_not_driven_by_position(self):
        h=(ROOT/'src/engine.h').read_text()
        m=(ROOT/'src/mpris.h').read_text()
        c=(ROOT/'src/engine.cpp').read_text()
        self.assertIn('current READ current NOTIFY currentChanged',h)
        self.assertIn('position READ position NOTIFY positionChanged',h)
        self.assertNotIn('&Engine::positionChanged,this,&MprisPlayer::publish',m)
        self.assertIn('comparable["mpris:trackid"]=trackPath().path()',m)
        self.assertIn('if(comparable!=lastMetadata)',m)
        self.assertIn('delta.insert("Metadata",wire)',m)
        self.assertIn('QVariant::fromValue(trackPath())',m)
        self.assertIn('if(previousTrack!=current_)emit currentChanged()',c)
        self.assertIn('if(previousPosition!=position_)emit positionChanged()',c)
    def test_account_library_distinct_from_local(self):
        e=(ROOT/'src/engine.cpp').read_text()
        go=(ROOT/'engine-extension/sailfish.go').read_text()
        p=(ROOT/'engine-extension/profile_library.go').read_text()
        b=(ROOT/'tools/build-core.sh').read_text()
        self.assertIn('kind=="profileArtists" || kind=="profileAlbums"',e)
        self.assertIn('SFProfileLibrary(session.data(),tab.data(),uid.data())',e)
        self.assertIn('c.UserID() != C.GoString(expectedID)',go)
        self.assertIn('c.gw("deezer.pageProfile"',p)
        self.assertIn('"user_id": c.uid()',p)
        self.assertIn('internal/deezer/sailfish_library.go',b)
        self.assertIn("go test -p 2 ./internal/deezer -run '^(TestSF|TestPrepareStream)'",b)
        self.assertIn('profileArtists',(ROOT/'qml/pages/HomePage.qml').read_text())
        self.assertIn('profileAlbums',(ROOT/'qml/pages/HomePage.qml').read_text())
    def test_ui_links_and_shared_components(self):
        for name in ('Artwork','MiniPlayer','LibraryTile'):
            self.assertTrue((ROOT/'qml/components'/f'{name}.qml').is_file())
        for name in ('HomePage','BrowsePage','QueuePage'):
            s=(ROOT/'qml/pages'/f'{name}.qml').read_text()
            self.assertIn('MiniPlayer {',s)
            self.assertIn('import "../components"',s)
        b=(ROOT/'qml/pages/BrowsePage.qml').read_text()
        self.assertIn('interval: 450',b)
        self.assertIn('requestQuery!==q',b)
        self.assertIn('var q=search.text.trim()',b)
        self.assertIn('if(requestToken>=0) return',b)
    def test_javascript_fixtures(self):
        if not shutil.which('node'):
            self.skipTest('Node.js optional; no installation required')
        subprocess.run(['node',str(ROOT/'tests/test_browse_model.js')],check=True)
if __name__=='__main__':unittest.main()
