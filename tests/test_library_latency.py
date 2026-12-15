"""Collection cache, scheduling and measured layout regressions."""
from pathlib import Path
import shutil, subprocess, unittest
ROOT=Path(__file__).resolve().parents[1]
class LibraryLatencyTests(unittest.TestCase):
    @unittest.skipUnless(shutil.which('node'),'Node unavailable')
    def test_actual_page_handlers(self):
        subprocess.run(['node',str(ROOT/'tests/test_library_latency.js')],check=True)
    def test_owner_scoped_snapshot_and_coalesced_network_request(self):
        s=(ROOT/'src/engine.cpp').read_text()
        cached=s.split('QVariantMap Engine::cachedLibrary(',1)[1].split('int Engine::requestLibrary',1)[0]
        for term in ('changeOwner()','owner.isEmpty()','signingOut_','profileSelecting_','row.value("owner").toString()==owner','row.value("kind").toString()==type'):
            self.assertIn(term,cached)
        reuse=s.split('int Engine::requestLibrary(',1)[1].split('void Engine::finishLibraryRequest',1)[0]
        for term in ('!force','age>=0&&age<60','connected_&&networkAvailable()','changeOwner()!=owner','return request(kind,QString())'):
            self.assertIn(term,reuse)
        self.assertIn('libraryRequests_[kind].append(token);return token;',s)
        self.assertIn('libraryRequests_.take(kind)',s)
        self.assertIn('for(int waiting:tokens)emit response(waiting,result)',s)
        self.assertIn('connect(this,&Engine::libraryChanged,this,[this]{libraryRefreshTimes_.clear();});',s)
        self.assertIn('row.value("rows").toList()==rows)return true;',s)
    def test_density_and_virtualized_shelves(self):
        q=(ROOT/'qml/pages/BrowsePage.qml').read_text();h=(ROOT/'qml/components/HomeShelf.qml').read_text()
        self.assertIn('property bool simpleRow: numberedTrack||episodeRow',q)
        self.assertIn('width: numberMeasure.implicitWidth',q)
        self.assertIn('!itemDelegate.episodeRow&&',q)
        self.assertNotIn('page.playbackOrder().tracks.length>0',q)
        self.assertNotIn('engine.offline.length',q)
        self.assertIn('orientation: ListView.Horizontal',h)
        self.assertIn('titleMetric.implicitHeight',h)
        self.assertNotIn('5.2*Theme.fontSizeSmall',h)
        self.assertIn('horizontalAlignment: shelf.sectionStyle?Text.AlignRight:Text.AlignLeft',h)
