"""Offline album and queue-order regressions; the SDK/device remain separate."""
from pathlib import Path
import os, hashlib, shutil, subprocess, tempfile, unittest
ROOT=Path(__file__).resolve().parents[1]
class AlbumOrderTests(unittest.TestCase):
    @unittest.skipUnless(shutil.which('node'), 'Node unavailable')
    def test_actual_js_and_qml_play_handlers(self):
        subprocess.run(['node',str(ROOT/'tests/test_album_order.js')],check=True)
    def test_catalog_scope_and_cache_verification(self):
        cpp=(ROOT/'src/engine.cpp').read_text();h=(ROOT/'src/engine.h').read_text()
        self.assertIn('localDataUnlocked_?albumCatalogs_:QVariantMap{}',h)
        self.assertIn('localDataUnlocked_&&offlineCacheVerified_',h)
        self.assertIn('readPrivateFile(dir_+"/album-catalogs.json"',cpp)
        self.assertIn('writeList(dir_+"/album-catalogs.json",records)',cpp)
        self.assertIn('profileSelecting_||signingOut_||!validID(album)',cpp)
        self.assertIn('members.contains(idOf(t))&&!validID(t.value("albumId").toString())',cpp)
        self.assertIn('album-catalogs.json',(ROOT/'tools/security-device.sh').read_text())
        self.assertIn('if(filterable&&!albumSequence)',(ROOT/'qml/pages/BrowsePage.qml').read_text())
        self.assertIn('playCollection(tracks,i,flow,false)',cpp)
        self.assertIn('SFStartQueue(data.data(),row,shuffled?1:0)',cpp)
        self.assertIn('placeholderText: I18n.t(engine.uiLanguage,"Search in playlist")',(ROOT/'qml/pages/BrowsePage.qml').read_text())
    @unittest.skipUnless(os.getenv('OD_UPSTREAM_SOURCE') and shutil.which('go'),'optional exact upstream source or Go unavailable')
    def test_actual_upstream_catalog_fixtures(self):
        upstream=Path(os.environ['OD_UPSTREAM_SOURCE']).resolve()
        with tempfile.TemporaryDirectory() as td:
            p=Path(td)
            for line in (ROOT/'tools/profile-client-preimages.sha256').read_text().splitlines():
                sha,name=line.split('  ',1); src=upstream/name; self.assertEqual(hashlib.sha256(src.read_bytes()).hexdigest(),sha);dst=p/name;dst.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(src,dst)
            subprocess.run(['git','apply',str(ROOT/'tools/profile-client.patch')],cwd=p,check=True)
            for line in (ROOT/'tools/album-identity-preimages.sha256').read_text().splitlines():
                sha,name=line.split('  ',1);dst=p/name
                if not dst.exists():dst.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(upstream/name,dst)
                self.assertEqual(hashlib.sha256(dst.read_bytes()).hexdigest(),sha)
            subprocess.run(['git','apply',str(ROOT/'tools/album-identity.patch')],cwd=p,check=True)
            client=(p/'internal/deezer/client.go').read_text();lib=(ROOT/'engine-extension/library_actions.go').read_text()
            dto=client[client.index('type restArtist struct'):client.index('// Search queries tracks')]
            cover=client[client.index('func gwCover('):client.index('// ---- REST DTOs')]
            valid='func sfValidID('+lib.split('func sfValidID(',1)[1].split('\n}',1)[0]+'\n}'
            (p/'fixture.go').write_text('package deezer\nimport("encoding/json";"fmt";"strconv")\ntype Client struct{}\nfunc(c *Client)restGet(string)([]byte,error){return nil,fmt.Errorf("not called")}\nconst albumPageSize=100\nconst maxTracks=5000\n'+dto+cover+valid+'\n')
            shutil.copy2(p/'internal/deezer/models.go',p/'models.go')
            for n in ('album_catalog.go','album_catalog_test.go'):shutil.copy2(ROOT/'engine-extension'/n,p/n)
            subprocess.run(['go','test','-count=1','fixture.go','models.go','album_catalog.go','album_catalog_test.go'],cwd=p,check=True,timeout=120)
