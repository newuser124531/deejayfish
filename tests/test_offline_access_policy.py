"""Exercise the exact local time predicates and the app's link-only sharing boundary."""
from pathlib import Path
import re
import os
import hashlib
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
ENGINE = (ROOT/'src/engine.cpp').read_text()

class OfflineAccessPolicyTests(unittest.TestCase):
    def test_thirty_day_window_and_receipt_boundary(self):
        # Evaluate the actual C++ constant and time predicates in isolation.
        declaration = re.search(r'static const qlonglong offlineWindow=[^;]+;', ENGINE).group()
        live = re.search(r'return offlineReady_&&verifiedAt_>0&&now>=verifiedAt_&&now-verifiedAt_<offlineWindow;', ENGINE).group()
        restore = re.search(r'if\((t<=0\|\|now<t\|\|now-t>=offlineWindow)\|\|', ENGINE).group(1)
        self.assertEqual(declaration, 'static const qlonglong offlineWindow=30LL*24*60*60;')
        compiler = shutil.which('c++')
        if not compiler:
            self.skipTest('C++ compiler unavailable')
        code = '''#include <cassert>
using qlonglong=long long;
''' + declaration + '''
bool live(bool offlineReady_, qlonglong verifiedAt_, qlonglong now) {''' + live + '''}
bool restore(qlonglong t, qlonglong now) {return !(''' + restore + ''');}
int main() {
    const qlonglong t=1700000000LL;
    const qlonglong day=86400;
    assert(offlineWindow==30*day);
    for(auto delta : { -1LL, 0LL, 7*day, 30*day-1, 30*day, 31*day }) {
        const bool valid=delta>=0 && delta<30*day;
        assert(live(true,t,t+delta)==valid);
        assert(restore(t,t+delta)==valid);
        assert(!live(false,t,t+delta));
    }
    assert(!live(true,0,t)); assert(!restore(0,t));
}
'''
        code='#include <initializer_list>\n'+code
        with tempfile.TemporaryDirectory() as work:
            src=Path(work)/'test.cpp'; binary=Path(work)/'test'
            src.write_text(code)
            subprocess.run([compiler,'-std=c++11',str(src),'-o',str(binary)],check=True)
            subprocess.run([str(binary)],check=True)

    def test_existing_access_guards_remain(self):
        for term in ('!linkedProfile()&&savedSession()', 'receipt.value("sessionHash").toByteArray()!=digest',
                     'receipt.value("userId").toString()!=retainedOwner', 'if(!connected_||!premium()',
                     'verifiedAt_=0;offlineReady_=false;QFile::remove(dir_+"/offline-access.json")',
                     'if(offlineMode_&&!premium())', 'if(r.value("loginError").toInt()==1)'):
            self.assertIn(term,ENGINE)

    def test_sharing_is_link_only_and_offline_cache_not_exported(self):
        share=ENGINE.split('void Engine::shareLink(',1)[1].split('\n}',1)[0]
        self.assertIn('validID(id)',share)
        self.assertIn('QGuiApplication::clipboard()->setText("https://www.deezer.com/"+kind+"/"+id)',share)
        for term in ('QFile', 'cacheKey', 'file://', 'SFPlayCached', 'QDesktopServices'):
            self.assertNotIn(term,share)
        self.assertIn('label: I18n.t(engine.uiLanguage,"Share link")', (ROOT/'qml/pages/NowPlayingPage.qml').read_text())
        download=(ROOT/'engine-extension/download_control.go').read_text()
        self.assertIn('mc.SailfishStoreDownload(ctx, key, meta, exact, size)',download)
        offline=(ROOT/'engine-extension/offline_start.go').read_text()
        self.assertIn('!meta.Encrypted || meta.Preview',offline)
        cast=ENGINE.split('void Engine::startCast(',1)[-1] if 'void Engine::startCast(' in ENGINE else ENGINE
        self.assertIn('||!connected_||!premium()||episode_',cast)
        self.assertIn('||!savedSession()',cast)
        go=(ROOT/'engine-extension/cast_control.go').read_text()
        self.assertIn('c.Login() != nil || c.UserID() != uid || !c.Account().Premium',go)
        self.assertNotIn('curMediaCache()',go)

    @unittest.skipUnless(os.getenv('OD_UPSTREAM_SOURCE') and shutil.which('git'), 'optional exact upstream source unavailable')
    def test_pinned_upstream_file_export_apis_removed(self):
        upstream=Path(os.environ['OD_UPSTREAM_SOURCE']).resolve()
        with tempfile.TemporaryDirectory() as tmp:
            folder=Path(tmp)
            for patch in ('profile-client', 'album-identity', 'no-file-export'):
                for line in (ROOT/'tools'/f'{patch}-preimages.sha256').read_text().splitlines():
                    sha,name=line.split('  ',1);dst=folder/name
                    if not dst.exists():
                        dst.parent.mkdir(parents=True,exist_ok=True)
                        shutil.copy2(upstream/name,dst)
                    self.assertEqual(hashlib.sha256(dst.read_bytes()).hexdigest(),sha)
                subprocess.run(['git','apply','--check',str(ROOT/'tools'/f'{patch}.patch')],cwd=folder,check=True)
                subprocess.run(['git','apply',str(ROOT/'tools'/f'{patch}.patch')],cwd=folder,check=True)
            patched=(folder/'corelib/deezercore.go').read_text()
            # The removed decoded-file exporters were the only context users in this file.
            # Go checks imports per file, not per package.
            self.assertNotRegex(patched, r'(?m)^\s*"context"\s*$')
            removed=('DZDownloadTrack','DZDownloadAlbum','DZDownloadPlaylist','DZDownloadDir','DZSetDownloadDir')
            for name in removed:
                self.assertNotRegex(patched,r'(?m)^//export '+name+r'\b')
                self.assertNotRegex(patched,r'\bfunc '+name+r'\(')
            for name in ('SaveTrack(', 'SaveAlbum(', 'SavePlaylist('):
                self.assertNotIn(name,patched)
            self.assertIn('//export DZDownloadForOffline',patched)
            self.assertIn('//export DZPlay',patched)
            script=(ROOT/'tools/build-core.sh').read_text()
            self.assertLess(script.index('git apply "$ROOT/tools/no-file-export.patch"'),script.index('go vet ./corelib'))
            self.assertIn('|'.join(removed),script)
            if shutil.which('gofmt'):
                subprocess.run(['gofmt','-d',str(folder/'corelib/deezercore.go')],stdout=subprocess.DEVNULL,check=True)
