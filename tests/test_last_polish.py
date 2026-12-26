"""Source-contract checks; full Qt/device execution is a separate test."""
import unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
def src(path):return (ROOT/path).read_text()
class LastPolishTests(unittest.TestCase):
    def test_move_any_nonplaying_occurrence(self):
        s=src('src/engine.cpp').split('void Engine::stageQueueRowEdit(',1)[1].split('void Engine::removeOffline(',1)[0]
        for text in ('QueueMove::activeAfter(playingIndex,from,to,queue_.size())','newIndex<0','shuffle_','queue_.at(source).toMap()!=expected','updated.move(from,to)','SFEditShuffledQueue(from,to,playingIndex,edit.source,target)'):
            self.assertIn(text,s)
    def test_queue_menu_and_duration(self):
        s=src('qml/pages/QueuePage.qml')
        for text in ('Move to play next','Move up','Move down','modelData.durationMs','engine.timeLabel'):
            self.assertIn(text,s)
    def test_retained_cache_owner_verified_before_engine(self):
        s=src('src/engine.cpp').split('void Engine::login(',1)[1].split('void Engine::importMacSession(',1)[0]
        self.assertLess(s.index('SFVerifyRetainedAccount'),s.index('DZInit('))
        self.assertIn('retainedMismatch',s)
        self.assertIn('!savedSession()&&retainedOwner.isEmpty()&&hasUnownedData()',s)
    def test_logout_preserves_media_and_locks_access(self):
        s=src('src/engine.cpp').split('void Engine::forgetSession(',1)[1].split('bool Engine::profileIdle',1)[0]
        self.assertLess(s.index('privateWrite(dir_+"/cache-owner"'),s.index('QFile::remove(sessionPath())'))
        self.assertIn('revokeOfflineAccess()',s)
        self.assertNotIn('resetCacheOnNextLaunch(',s)
        self.assertNotIn('offline_.clear()',s)
        self.assertIn('localDataUnlocked_?offline_',src('src/engine.h'))
    def test_service_podcast_favourites(self):
        s=src('engine-extension/pipe_features.go')
        for text in ('addPodcastToFavorite','removePodcastFromFavorite','userFavorites{podcasts','hasNextPage','sfText(podcast["id"]) != id','state != on'):
            self.assertIn(text,s)
        self.assertIn('SailfishPodcastFavorite',src('engine-extension/sailfish.go'))
        self.assertIn('Favourite podcasts',src('qml/pages/BrowsePage.qml'))
    def test_polished_collection_actions(self):
        self.assertNotIn('showDownload:',src('qml/pages/BrowsePage.qml'))
        self.assertNotIn('Live stations from Deezer',src('qml/pages/RadioPage.qml'))
        self.assertIn('liveEvents(first:',src('engine-extension/next_features.go'))
if __name__=='__main__':unittest.main()
