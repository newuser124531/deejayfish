"""Static integration contracts; actual lifecycle tests require the Jolla."""
import re
import unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
CPP=(ROOT/'src/engine.cpp').read_text()
H=(ROOT/'src/engine.h').read_text()

def body(name,next_name):
    return CPP.split('Engine::'+name+'(',1)[1].split('Engine::'+next_name+'(',1)[0]

class RetainedAccountTests(unittest.TestCase):
    def test_signout_does_not_delete_personal_files(self):
        s=body('forgetSession','profileIdle')
        self.assertIn('QFile::remove(sessionPath())',s)
        self.assertIn('QFile::remove(rootDir_+"/session-inbox")',s)
        self.assertEqual(set(re.findall(r'QFile::remove\(([^)]+)\)',s.split('bool Engine::profileIdle',1)[0])),{'sessionPath(','rootDir_+"/session-inbox"','marker'})
        self.assertIn('revokeOfflineAccess()',s)
        for name in ('pendingChanges_','librarySnapshots_','pendingDownloads_','artists_','recent_','radios_','pinned_','offline_','downloadExclusions_'):
            self.assertNotIn(name+'.clear()',s)
        self.assertNotIn('storeLocal()',s)
        self.assertNotIn('resetCacheOnNextLaunch',s)
        self.assertLess(s.index('privateWrite(dir_+"/cache-owner"'),s.index('QFile::remove(sessionPath())'))
    def test_waiting_queue_can_sign_out_without_cancellation(self):
        s=body('forgetSession','profileIdle')
        self.assertNotIn('||downloading_',s)
        self.assertIn('if(downloadInFlight_){pauseDownloads();',s)
        self.assertIn('!pendingDownloads_.isEmpty()&&!persistDownloads()',s)
        self.assertNotIn('cancelDownload()',s)
        self.assertIn('syncingChanges_',s)
    def test_startup_locks_retained_data_until_verified(self):
        s=body('Engine','ensurePrivateStorage')
        self.assertIn('if(!linkedProfile()&&savedSession()&&readRetainedOwner(owner)&&(owner.isEmpty()||verifiedCacheOwner()==owner)){',s)
        self.assertEqual(s.count('unlockLocalData()'),1)
        self.assertNotIn('loadLocal()',s)
        self.assertIn('localDataUnlocked_=false',H)
    def test_reauth_verifies_before_pins_and_player_and_unlock(self):
        s=body('login','importMacSession')
        indices=[s.index(t) for t in ('SFVerifyRetainedAccount','readList(metadataPath)','SFSetPins','if(!DZInit(', 'if(r.value("unexpectedAccount")','if(r.value("retainedMismatch")','privateWrite(dir_+"/cache-owner"','unlockLocalData()')]
        self.assertEqual(indices,sorted(indices))
        self.assertIn('!savedSession()&&retainedOwner.isEmpty()&&hasUnownedData()',s)
    def test_restore_all_lists_and_pause_state(self):
        s=body('unlockLocalData','storeLocal')
        self.assertIn('loadLocal()',s)
        for f in ('download-queue.json','pending-changes.json','library-snapshots.json','downloadsPaused'):
            self.assertIn(f,s)
        for f in ('offline.json','artists.json','recent.json','radios.json','pinned.json','download-exclusions.json'):
            self.assertIn(f,body('loadLocal','unlockLocalData'))
        self.assertIn('downloading_=!pendingDownloads_.isEmpty()',s)
        self.assertIn('updateDownloadNetwork()',body('login','importMacSession'))
    def test_locked_getters_and_writes(self):
        for name in ('pendingChanges_','pinned_','offline_','artists_','recent_','radios_'):
            self.assertIn('return localDataUnlocked_?'+name+':QVariantList{};',H)
        for name,next_name in [('storeLocal','setMessage'),('refreshOffline','clearOffline'),('syncPins','toggleCurrentFavourite'),('artworkSource','cacheOfflineArtwork'),('persistDownloads','updateDownloadNetwork'),('cancelDownload','setDownloadQuality'),('toggleRadioFavorite','playRadio'),('togglePin','playlistEdit'),('discardPendingChange','bufferNetworkAllowed'),('requestOfflineStorageUsage','isPinned'),('changeOwner','canStageChanges')]:
            self.assertIn('localDataUnlocked_',body(name,next_name),name)
        self.assertIn('if(!signingOut_)done(r)',body('run','savedSession'))
    def test_cache_clear_does_not_release_owner(self):
        self.assertNotIn('QFile::remove(dir_+"/cache-owner")',CPP)
        self.assertIn('if(!localDataUnlocked_)',body('resetCacheOnNextLaunch','forgetSession'))
        self.assertNotIn('logout',body('resetCacheOnNextLaunch','forgetSession'))
    def test_confirm_copy_and_ui(self):
        q=(ROOT/'qml/pages/ConfirmPage.qml').read_text()
        self.assertIn('stay on this device',q)
        self.assertIn('same Deezer account',q)
        self.assertNotIn('history are cleared',q)
        for page in ('HomePage','SettingsPage','AppActionsPage'):
            self.assertIn('engine.localDataUnlocked',(ROOT/('qml/pages/'+page+'.qml')).read_text())
