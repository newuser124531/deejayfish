"""RC5 host checks; no live credentials, provider requests or device runtime."""
from pathlib import Path
import shutil, subprocess, tempfile, unittest
ROOT=Path(__file__).resolve().parents[1]
class QueueProfileTests(unittest.TestCase):
    @unittest.skipUnless(shutil.which('g++'),'C++ compiler optional')
    def test_playing_occurrence_index_exhaustive(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp); (p/'test.cpp').write_text(r'''
#include "queuemove.h"
#include <vector>
#include <cassert>
int main(){
 for(int n=1;n<=50;++n)for(int a=0;a<n;++a)for(int f=0;f<n;++f)for(int t=0;t<n;++t){
  int result=QueueMove::activeAfter(a,f,t,n);
  if(f==a||f==t){assert(result==-1);continue;}
  // Unique occurrence markers stand in for even identical track metadata.
  std::vector<int> q;for(int i=0;i<n;++i)q.push_back(i);
  int moved=q[f];q.erase(q.begin()+f);q.insert(q.begin()+t,moved);
  assert(result>=0&&result<n&&q[result]==a&&q[t]==f);
 }
 assert(QueueMove::activeAfter(0,-1,1,2)==-1);
 assert(QueueMove::activeAfter(0,1,2,2)==-1);
 assert(QueueMove::activeAfter(-1,0,1,2)==-1);
}
''')
            subprocess.run(['g++','-std=c++11','-O2','-I',str(ROOT/'src'),str(p/'test.cpp'),'-o',str(p/'test')],check=True)
            subprocess.run([str(p/'test')],check=True)
    def test_overflow_and_long_press_are_distinct(self):
        q=(ROOT/'qml/pages/QueuePage.qml').read_text()
        overflow=q.split('OverflowButton { id: more;',1)[1].split('\n',1)[0]
        self.assertIn('onClicked: row.songActions()',overflow)
        self.assertNotIn('openMenu()',overflow)
        self.assertIn('onPressAndHold: {held=true;row.closeSwipe();row.openMenu()}',q)
        for action in ('Move to play next','Move up','Move down','Remove from queue','Play','Song actions'):
            self.assertTrue('text: "'+action+'"' in q or 'text: I18n.t(engine.uiLanguage,"'+action+'")' in q, action)
    def test_queue_controls_use_displayed_rows_in_shuffle(self):
        page=(ROOT/'qml/pages/QueuePage.qml').read_text()
        self.assertNotIn('!engine.shuffle',page)
        self.assertIn('engine.moveQueueItem(from,to,expected)',page)
        actions=(ROOT/'qml/pages/TrackActions.qml').read_text()
        self.assertIn('engine.moveQueueItemNext(sourceQueueRow,track)',actions)
        self.assertIn('else engine.enqueue(music,true,offlineSource)',actions)
    def test_family_discovery_and_selection_boundaries(self):
        g=(ROOT/'engine-extension/family_profiles.go').read_text()
        for s in ('sfCanProbeProfile(rows, id)','isLoggableAs','cookiejar.New(nil)','http.ErrUseLastResponse','sfProbeProfileIdentity','"profileVerified": true, "gateway": status'):
            self.assertIn(s,g)
        for s in ('DZInit','SFConfigure','os.WriteFile','SFVerifyRetainedAccount','mutation{'):
            self.assertNotIn(s,g)
        q=(ROOT/'qml/pages/FamilyProfilesPage.qml').read_text()
        self.assertIn('Switching profile…',q)
        self.assertNotIn('Reopen DeejayFish',q)
        self.assertIn('p.current===true||p.primary===true||p.linkedLogin===true',q)
        self.assertIn('engine.request("switchProfile",id)',q)
        self.assertIn('modelData.linkedLogin===true',q)
        self.assertIn('if(!engine.connected)',q)
    def test_compact_home_profile_header(self):
        q=(ROOT/'qml/pages/HomePage.qml').read_text()
        header=q.split('PageHeader {',1)[1].split('Label {',1)[0]
        self.assertIn('Profiles',header)
        self.assertIn('FamilyProfilesPage.qml',header)
        self.assertNotIn('id: profileLink',q)
        self.assertIn('enabled: engine.connected',header)
    def test_context_probe_reports_status_only(self):
        g=(ROOT/'engine-extension/family_profiles.go').read_text()
        self.assertIn('source.Jar.Cookies(gwURL)',g)
        self.assertIn('if status == "different"',g)
        self.assertIn('if account == "different"',g)
        self.assertIn('"accountContext": account, "jwtContext": withJWT',g)
        self.assertIn('jwtCookie.Valid() == nil',g)
        self.assertNotIn('req.Header.Set("Authorization", "Bearer "+jwt)',g.split('func sfFamilyGatewayProbe',1)[1])
    @unittest.skipUnless(shutil.which('go'),'Go compiler optional')
    def test_family_go_fixtures(self):
        # Compile the actual profile module plus the actual common parser/HTTP
        # helpers; only the live family lookup and upstream user agent are stubs.
        # The pinned SDK runs these same Go tests in the full upstream package.
        ext=ROOT/'engine-extension'
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)
            for name in ('family_profiles.go','family_profiles_test.go'):shutil.copy2(ext/name,p/name)
            pipe=(ext/'pipe_features.go').read_text();lib=(ext/'library_actions.go').read_text()
            helpers=pipe.split('const sfAuthURL',1)[1].split('func sfSafeHTTPS',1)[0]
            http=pipe.split('func sfHTTP(',1)[1].split('func sfPipeQuery(',1)[0]
            valid=lib.split('func sfValidID(',1)[1].split('\n}',1)[0]+'\n}'
            (p/'helpers.go').write_text('package deezer\nimport("bytes";"context";"encoding/json";"errors";"io";"net/http";"strconv")\nconst sfAuthURL'+helpers+'func sfHTTP('+http+'func sfValidID('+valid+'\nconst userAgent="fixture"\nfunc sfPrimaryPipeOperation(ctx context.Context,session,expected,query string,vars sfObject,mutation bool)(sfObject,error){return nil,sfPipeError}\n')
            subprocess.run(['go','test','-count=1','family_profiles.go','family_profiles_test.go','helpers.go'],cwd=p,check=True,timeout=120)
