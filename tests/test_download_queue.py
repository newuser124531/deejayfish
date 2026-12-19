"""RC3 source integration regressions. Real transfers and Qt/Silica runtime need device testing."""
from pathlib import Path
import unittest
ROOT=Path(__file__).resolve().parents[1]
CPP=(ROOT/'src/engine.cpp').read_text()
H=(ROOT/'src/engine.h').read_text()
def body(start,end):return CPP.split('Engine::'+start+'(',1)[1].split('Engine::'+end+'(',1)[0]
class DownloadQueueTests(unittest.TestCase):
    def test_enqueue_does_not_clear_or_reject_active_queue(self):
        s=body('saveOffline','persistDownloads')
        self.assertNotIn('pendingDownloads_.clear()',s)
        self.assertNotIn('if(downloading_||',s)
        self.assertIn('auto next=pendingDownloads_,saved=offline_',s)
        self.assertIn('next.append(t)',s)
        self.assertIn('!wasDownloading&&!pendingDownloads_.isEmpty()',s)
    def test_account_and_kind_guard(self):
        s=body('saveOffline','persistDownloads')
        for term in ('!localDataUnlocked_','!connected_','!premium()','signingOut_','loginPending_','!validID(id)','isEpisode','isLiveRadio'):
            self.assertIn(term,s)
    def test_duplicate_membership_and_quality(self):
        s=body('saveOffline','persistDownloads')
        for term in ('queuedRows.value(id,-1)','savedRows.value(id,-1)','mergeDownloadMetadata(next[row].toMap(),t)','mergeDownloadMetadata(old,t)','requestedQuality','queuedRows.insert(id,next.size())'):
            self.assertIn(term,s)
        self.assertLess(s.index('mergeDownloadMetadata(next[row].toMap(),t)'),s.index('t["requestedQuality"]=requested'))
    def test_atomic_queue_write_before_memory_change(self):
        s=body('replaceDownloads','saveOffline')
        self.assertIn('!localDataUnlocked_',s)
        self.assertIn('10000',s);self.assertIn('32*1024*1024',s)
        self.assertLess(s.index('privateWrite(dir_+"/download-queue.json",data)'),s.index('pendingDownloads_=next'))
        self.assertIn('f.setPermissions(QFileDevice::ReadOwner|QFileDevice::WriteOwner)',CPP)
    def test_single_worker_and_identity_safe_completion(self):
        s=body('downloadNext','pauseDownloads')
        self.assertIn('if(!localDataUnlocked_||downloadInFlight_)return',s)
        self.assertIn('downloadPaused',s);self.assertIn('SFBeginDownload()',s);self.assertIn('SFEndDownload()',s)
        self.assertIn('const int row=downloadRow(pendingDownloads_,id)',s)
        self.assertIn('if(row>=0&&!cancel_)',s)
        self.assertIn('auto record=pendingDownloads_[row].toMap()',s)
        self.assertLess(s.index('writeList(dir_+"/offline.json",saved)'),s.index('next.removeAt(row)'))
        self.assertNotIn('removeFirst()',s)
    def test_cancel_persists_before_interrupt_and_blocks_readd_race(self):
        s=body('cancelDownloadItem','setDownloadQuality')
        self.assertLess(s.index('replaceDownloads(next)'),s.index('SFInterruptDownload()'))
        self.assertIn('id==activeDownloadId_&&!queuedRows.contains(id)',body('saveOffline','persistDownloads'))
        s=body('cancelDownload','moveDownload')
        self.assertLess(s.index('replaceDownloads({})'),s.index('SFInterruptDownload()'))
    def test_reorder_and_individual_pause(self):
        s=body('moveDownload','setDownloadItemPaused')
        self.assertIn('id==activeDownloadId_',s);self.assertIn('next.move(row,target)',s);self.assertIn('replaceDownloads(next)',s)
        s=body('setDownloadItemPaused','cancelDownloadItem')
        self.assertLess(s.index('replaceDownloads(next)'),s.index('SFInterruptDownload()'))
        self.assertIn('t["downloadPaused"]=paused',s)
        self.assertIn('while(row<pendingDownloads_.size()',body('downloadNext','pauseDownloads'))
    def test_ui_exposes_enqueue_and_queue(self):
        a=(ROOT/'qml/pages/TrackActions.qml').read_text()
        line=next(line for line in a.splitlines() if 'a:"download"' in line)
        self.assertIn('Add to download queue',line);self.assertNotIn('!engine.downloading',line);self.assertNotIn('!engine.busy',line)
        for page in ('HomePage','BrowsePage','SettingsPage'):
            self.assertIn('DownloadQueuePage.qml',(ROOT/f'qml/pages/{page}.qml').read_text())
        q=(ROOT/'qml/pages/DownloadQueuePage.qml').read_text()
        for name in ('downloadQueue','downloadEstimate','moveDownload','setDownloadItemPaused','cancelDownloadItem','pauseDownloads','resumeDownloads'):
            self.assertIn('engine.'+name,q);self.assertIn(name,H)
        self.assertIn('if(!localDataUnlocked_)return {};',body('downloadQueue','downloadEstimate'))
    def test_removable_media_permission_and_storage_identity(self):
        d=(ROOT/'harbour-deejayfish.desktop').read_text()
        self.assertIn('Permissions=Audio;Internet;RemovableMedia;WebView',d);self.assertIn('ApplicationName=OpenDeezer',d)
