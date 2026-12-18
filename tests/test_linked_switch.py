"""Linked-profile storage and authentication contracts. SDK/device validation separate."""
from pathlib import Path
import hashlib, os, shutil, subprocess, tempfile, unittest
ROOT=Path(__file__).resolve().parents[1]
class LinkedSwitchTests(unittest.TestCase):
    def test_private_profile_storage(self):
        s=(ROOT/'src/engine.cpp').read_text()
        start=s.split('bool Engine::ensurePrivateStorage()',1)[1].split('Engine::~Engine',1)[0]
        for value in ('QLockFile(rootDir_+"/engine.lock")','parts[0]!=rootOwner_','privateDirectory(profiles)||!privateDirectory(family)||!privateDirectory(target)','dir_=target','owner!=profileId_'):
            self.assertIn(value,start)
        login=s.split('void Engine::login(',1)[1].split('void Engine::importMacSession',1)[0]
        self.assertLess(login.index('SFVerifyLinkedProfile'),login.index('SFSetPins'))
        self.assertLess(login.index('SFVerifyRetainedAccount'),login.index('DZInit('))
        self.assertIn('if(!linkedProfile()&&!privateWrite(sessionPath(),secret))',login)
        self.assertIn('return rootDir_+"/session"',(ROOT/'src/engine.h').read_text())
    def test_switch_restarts_instead_of_reassigning_player(self):
        s=(ROOT/'src/engine.cpp').read_text().split('void Engine::selectFamilyProfile(',1)[1].split('QVariantMap Engine::pipeRequest',1)[0]
        self.assertIn('SFVerifyLinkedProfile',s)
        self.assertLess(s.index('persistDownloads()'),s.index('privateWrite(marker'))
        self.assertLess(s.index('privateWrite(marker'),s.index('restartApplication()'))
        self.assertNotIn('DZInit(',s)
        self.assertIn('if(id=="main"&&linkedProfile())',s)
        self.assertIn('signingOut_=true',s)
    def test_all_authenticated_clients_use_profile_context(self):
        for name in ('sailfish.go','download_control.go','cast_control.go'):
            s=(ROOT/'engine-extension'/name).read_text();self.assertIn('deezer.NewSailfish(',s);self.assertNotIn('deezer.New(C.GoString(session))',s);self.assertNotIn('deezer.New(session)',s)
        p=(ROOT/'tools/profile-client.patch').read_text()
        for value in ('deezer.NewSailfish(C.GoString(arl))','userID != c.sfProfile','c.sfInvalidateProfile()','sfNonExplicitGatewayTrack','sfGatewayCredentials()'):self.assertIn(value,p)
        s=(ROOT/'engine-extension/pipe_features.go').read_text();self.assertIn('if selected != expected {',s);self.assertIn('mutation || query != sfFamilyQuery',s)
    @unittest.skipUnless(os.getenv('OD_UPSTREAM_SOURCE') and shutil.which('go'),'optional exact upstream source or Go unavailable')
    def test_actual_patched_login_fixtures(self):
        upstream=Path(os.environ['OD_UPSTREAM_SOURCE']).resolve()
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)
            for line in (ROOT/'tools/profile-client-preimages.sha256').read_text().splitlines():
                sha,name=line.split('  ',1);src=upstream/name;self.assertEqual(hashlib.sha256(src.read_bytes()).hexdigest(),sha);dst=p/name;dst.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(src,dst)
            subprocess.run(['git','apply',str(ROOT/'tools/profile-client.patch')],cwd=p,check=True)
            client=(p/'internal/deezer/client.go').read_text();auth=client[client.index('// ErrARLExpired'):client.index('func (c *Client) getRestURL()')]
            ads=(upstream/'internal/deezer/ads.go').read_text();cadence=ads[ads.index('type AdCadence struct'):ads.index('// SetAdsDisabled')]
            (p/'client.go').write_text('package deezer\nimport("context";"encoding/json";"errors";"fmt";"io";"net";"net/http";"net/url";"strings";"sync";"sync/atomic";"syscall";"time")\n'+auth+'\n'+cadence)
            ext=ROOT/'engine-extension'
            for name in ('family_profiles.go','family_profiles_test.go','profile_context.go','profile_context_test.go'):shutil.copy2(ext/name,p/name)
            shutil.copy2(upstream/'internal/deezer/family.go', p/'upstream_family.go')
            pipe=(ext/'pipe_features.go').read_text();lib=(ext/'library_actions.go').read_text();a=pipe[pipe.index('const sfAuthURL'):pipe.index('func sfSafeHTTPS')];b=pipe[pipe.index('func sfHTTP('):pipe.index('func sfStationID(')];valid='func sfValidID('+lib.split('func sfValidID(',1)[1].split('\n}',1)[0]+'\n}'
            (p/'helpers.go').write_text('package deezer\nimport("bytes";"context";"encoding/json";"errors";"io";"net/http";"strconv";"strings";"time")\n'+a+b+valid+'\n')
            subprocess.run(['go','test','-count=1','client.go','helpers.go','upstream_family.go','family_profiles.go','family_profiles_test.go','profile_context.go','profile_context_test.go'],cwd=p,check=True,timeout=120)
