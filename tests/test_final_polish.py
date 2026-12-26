from pathlib import Path
import unittest
ROOT=Path(__file__).resolve().parents[1]
class FinalPolishTests(unittest.TestCase):
    def test_queue_actions_and_current_occurrence_guard(self):
        q=(ROOT/'qml/pages/QueuePage.qml').read_text()
        c=(ROOT/'src/engine.cpp').read_text()
        for fragment in ['drag.axis: Drag.XAxis','Remove from queue','row.openMenu()','engine.removeQueueItem(index,modelData)','action:"clearQueue"','onQueueChanged: row.closeSwipe()']:
            self.assertIn(fragment,q)
        part=c.split('void Engine::stageQueueRowEdit(',1)[1].split('void Engine::removeOffline(',1)[0]
        for fragment in ['source==index_', 'queue_.at(source).toMap()!=expected','edit.original!=queue_||edit.source==playingIndex','updated.removeAt(edit.source)','playingIndex-(edit.source<playingIndex?1:0)','QVariantList{queue_.at(playingIndex)}','if(stopFlow)flow_=false','SFReplaceQueue(q.data(),newIndex,playingIndex)']:
            self.assertIn(fragment,part)
        for forbidden in ['DZPlay(', 'editPlaylist', 'removeOffline(', 'DZStop()', 'DZSetGapless(', 'DZClearPreload()']:
            self.assertNotIn(forbidden,part)
        self.assertIn('engine.clearQueue()', (ROOT/'qml/pages/ConfirmPage.qml').read_text())
    def test_artist_top_only_on_first_successful_load(self):
        b=(ROOT/'qml/pages/BrowsePage.qml').read_text()
        self.assertNotIn('artistTopTimer',b)
        self.assertNotIn('artistTopPending',b)
        self.assertIn('receivedInitialResult=true',b)
        self.assertIn('page.receivedInitialResult && !page.loading',b)
        self.assertNotIn('label: "More"',b)
        self.assertIn('IconButton { width: inlineControls.controlWidth',b)
        self.assertIn('OverflowButton { width: inlineControls.controlWidth',b)
    def test_tours_are_separate_and_opt_in(self):
        info=(ROOT/'qml/pages/InfoPage.qml').read_text();tours=(ROOT/'qml/pages/ArtistToursPage.qml').read_text()
        self.assertLess(info.index('title: "Upcoming dates"'),info.index('text: "Biography"'))
        self.assertIn('ArtistToursPage.qml',info);self.assertNotIn('"artistTours"',info)
        self.assertIn('engine.request("artistTours",artistId)',tours)
        self.assertIn('Back to artist information',tours)
    def test_remote_capabilities_and_no_os_changes(self):
        m=(ROOT/'src/mpris.h').read_text();c=(ROOT/'src/engine.cpp').read_text()
        self.assertIn('return e->canSkipNext()',m);self.assertIn('return e->canSkipPrevious()',m)
        self.assertIn('repeat_==1||(!casting()&&!offlineMode_&&connected_&&flow_)',c)
        self.assertIn('void Next(){e->next();}',m);self.assertIn('void Previous(){e->previous();}',m)
        self.assertNotIn('MediaKey {',(ROOT/'qml/harbour-deejayfish.qml').read_text())
    def test_actions_use_flat_rows(self):
        app=(ROOT/'qml/pages/AppActionsPage.qml').read_text()
        self.assertIn('ActionRow {',app);self.assertNotIn('Button {',app)
        self.assertIn('ActionRow {', (ROOT/'qml/pages/TrackActions.qml').read_text())
if __name__=='__main__':unittest.main()
