"""0.12.4 behavioural JS fixtures and source contracts (not device UI tests)."""
from pathlib import Path
import unittest, shutil, subprocess
ROOT=Path(__file__).resolve().parents[1]
def src(path):return (ROOT/path).read_text()
class InteractionPolishTests(unittest.TestCase):
    @unittest.skipUnless(shutil.which('node'),'Node.js optional')
    def test_interaction_fixtures(self):
        subprocess.run(['node',str(ROOT/'tests/test_interaction_polish.js')],check=True)
    def test_grip_drag_uses_guarded_queue_api_once_on_release(self):
        s=src('qml/pages/QueuePage.qml')
        for item in ('id: dragHandleArea','preventStealing: true','onPressed: {if(!page.beginDrag(mouse.y))mouse.accepted=false}', 'onPositionChanged: if(page.dragging)page.updateDrag(mouse.y)','onReleased: page.finishDrag(mouse.y)','onCanceled: page.cancelDrag()', 'interactive: !page.dragging', 'onQueueChanged: page.cancelDrag()', 'onCanDragChanged: if(!canDrag)cancelDrag()', 'queueView.contentY=Math.max(low,Math.min(high,','engine.moveQueueItem(from,to,expected)'):
            self.assertIn(item,s)
        self.assertIn('drag.axis: Drag.XAxis',s)
        self.assertIn('Remove from queue',s)
        self.assertIn('modelData.durationMs',s)
        self.assertNotIn('engine.moveQueueItem',s.split('function updateDrag(y)',1)[1].split('function cancelDrag()',1)[0])
    def test_move_next_capture_is_scoped_to_successful_queue_move(self):
        s=src('src/engine.cpp').split('void Engine::processQueueEdits()',1)[1].split('void Engine::removeOffline(',1)[0]
        capture='if(moveNext)emit queueMoveNextAboutToChange(from,to);'
        self.assertIn('const bool moveNext=edit.kind==QueueEdit::MoveNext;',s)
        self.assertEqual(s.count(capture),2)
        self.assertIn(capture+'\n        queue_=updated;',s)
        self.assertLess(s.index('if(outcome!=1)'),s.rindex(capture))
        page=src('qml/pages/QueuePage.qml')
        self.assertIn('onQueueMoveNextAboutToChange:',page)
        self.assertNotIn('captureMoveNextAnchor',page.split('onQueueChanged:',1)[1].split('onQueueMoveNextAboutToChange:',1)[0])
    def test_podcast_shelf_and_inline_favourite(self):
        s=src('qml/pages/BrowsePage.qml')
        self.assertIn('engine.request(kind==="podcasts"&&!q?"favoritePodcasts":kind,q)',s)
        self.assertIn('SectionHeader { visible: page.kind==="podcasts";',s)
        self.assertIn('engine.setFavorite("podcast",String(entry.item.id),itemDelegate.podcastFavourite===0)',s)
        self.assertIn('itemDelegate.podcastFavourite>=0',s)
        self.assertNotIn('title: "Favourite podcasts"; glyph:',s)
        self.assertIn('if(firstFocus && kind==="search")',s)
    def test_native_login_retry_is_bounded_and_fails_closed(self):
        q=src('qml/pages/NativeLoginPage.qml');js=src('qml/pages/native-login-frame.js')
        self.assertIn('data.pending===true&&data.session===undefined&&page.attempts<3',q)
        self.assertIn('else if (found.length === 0 && !sawArl) result.pending = true',js)
        self.assertIn('String(view.url)===attemptUrl',q)
        self.assertIn('!page.awaitingReply',q)
        self.assertIn('if(engine.connected){pageStack.pop();return}',q)
        self.assertNotIn('engine.login(data.session); pageStack.pop()',q)
        self.assertIn('onStatusChanged: if (status===PageStatus.Active && engine.connected)',src('qml/pages/LoginPage.qml'))
if __name__=='__main__':unittest.main()
