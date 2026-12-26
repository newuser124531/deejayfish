"""Static contracts for new actions; live service and playback are device tests."""
from pathlib import Path
import re
import unittest
ROOT = Path(__file__).resolve().parents[1]
class ActionContracts(unittest.TestCase):
    def test_context_actions_are_connected(self):
        q=(ROOT/'qml/pages/TrackActions.qml').read_text()
        for a in ('play','next','queue','radio','shuffle','like','unlike','share','artist','album','playlist','removePlaylist','create','download','removeDownload'):
            self.assertIn('a:"'+a+'"',q)
            self.assertIn('action==="'+a+'"',q)
        self.assertIn('engine.editPlaylistTracks("remove",playlistId',q)
        self.assertIn('offlineSource:offlineBrowse',(ROOT/'qml/pages/BrowsePage.qml').read_text())
    def test_account_mutations_and_share_scope(self):
        c=(ROOT/'src/engine.cpp').read_text(); go=(ROOT/'engine-extension/sailfish.go').read_text()
        self.assertIn('SFMutateLibrary(session.data(),uid.data(),body.data())',c)
        self.assertIn('c.UserID() != C.GoString(expectedID)',go)
        self.assertIn('QGuiApplication::clipboard()->setText("https://www.deezer.com/"+kind+"/"+id)',c)
        self.assertIn('"status":1',(ROOT/'engine-extension/library_actions.go').read_text())
    def test_cache_removal_uses_live_owner(self):
        c=(ROOT/'engine-extension/cache_actions.go').read_text(); b=(ROOT/'tools/build-core.sh').read_text()
        for frag in ('c.mu.Lock()', 'defer c.mu.Unlock()', 'defer c.saveIndexLocked()', 'c.writing', 'delete(c.entries, k)', 'delete(c.metas, k)', 'previous != c'):
            self.assertIn(frag,c)
        self.assertIn('sh "$ROOT/tools/patch-cache.sh"',b)
        self.assertIn('go test -p 2 ./internal/mediacache -run "^TestSF"',b)
    def test_queue_update_does_not_restart_current_track(self):
        c=(ROOT/'src/engine.cpp').read_text().split('void Engine::enqueue(',1)[1].split('void Engine::removeOffline(',1)[0]
        self.assertIn('playingIndex+1:updated.size()',c)
        self.assertIn('SFEnqueue(q.data(),playingIndex,playNext?1:0)',c)
        bridge=(ROOT/'engine-extension/playlist_queue.go').read_text()
        self.assertIn('engineQ.Index() != playing',bridge)
        self.assertIn('q.InsertAfterCurrent(tracks...)',bridge)
        self.assertIn('if(outcome==2)',c)
        self.assertLess(c.index('if(outcome==2)'),c.index('queueEdits_.removeFirst();',c.index('if(outcome==2)')))
        self.assertNotIn('DZPlay(',c)
    def test_layout_preferences_persist(self):
        c=(ROOT/'src/engine.cpp').read_text(); q=(ROOT/'qml/pages/BrowsePage.qml').read_text()
        for key in ('albumGrid','purpleAccent'):
            self.assertIn('settings.value("'+key+'",'+('false' if key=='albumGrid' else 'true')+')',c)
            self.assertIn('setValue("'+key+'",v)',c)
        self.assertIn('SilicaGridView',q)
        self.assertIn('Browse.searchRows(groups,category,completedQuery)',q)
if __name__=='__main__':unittest.main()
