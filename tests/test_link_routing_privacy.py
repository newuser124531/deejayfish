"""Exercise the retiring shell chooser against isolated native-default fixtures."""
import configparser
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
BROWSER='sailfish-browser.desktop'
TUBE='harbour-tubefish-links.desktop'
ROUTER='harbour-deejayfish-links.desktop'
SHARED='harbour-deejayfish-shared-links.desktop'

class LinkRoutingTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name);self.apps=self.root/'applications';self.apps.mkdir()
        self.bin=self.root/'bin';self.bin.mkdir()
        for name in (BROWSER,TUBE,ROUTER,SHARED): (self.apps/name).touch()
        self.config=self.root/'config';self.config.mkdir()
        self.state=self.config/'deejayfish-link-router'/'state'
        self.http=self.root/'http';self.https=self.root/'https'
        self.defaults(BROWSER)
        mock=self.bin/'xdg-mime'
        mock.write_text('''#!/bin/sh
set -eu
case "$1" in
  query) scheme=${3##*/}; cat "$FIXTURE/$scheme";;
  default) scheme=${3##*/}; [ "${FAIL_SCHEME:-}" != "$scheme" ] || exit 1; printf '%s\\n' "$2" > "$FIXTURE/$scheme";;
  *) exit 2;;
esac
''')
        mock.chmod(0o755)
        self.script=self.root/'routing.sh'
        source=(ROOT/'tools/retire-link-chooser.sh').read_text().replace('APPS=/usr/share/applications','APPS="'+str(self.apps)+'"')
        if os.getuid()==0:
            source=source.replace('[ "$uid" != 0 ]', '[ "$uid" = 0 ]')
        self.script.write_text(source)
        self.env=dict(os.environ,PATH=str(self.bin)+os.pathsep+os.environ['PATH'],XDG_CONFIG_HOME=str(self.config),FIXTURE=str(self.root))
    def defaults(self,a,b=None):
        self.http.write_text(a+'\n');self.https.write_text((a if b is None else b)+'\n')
    def values(self):return self.http.read_text().strip(),self.https.read_text().strip()
    def manage(self,action,ok=True,**kwargs):
        r=subprocess.run(['sh',str(self.script)],env=dict(self.env,**kwargs),capture_output=True,text=True)
        self.assertEqual(r.returncode==0,ok,r.stdout+r.stderr)
        return r.stdout
    def record(self,previous,router,legacy=False):
        self.state.parent.mkdir(mode=0o700,exist_ok=True)
        path=self.state.with_name('state.json') if legacy else self.state
        if legacy:
            import json
            path.write_text(json.dumps({'schema':1,'previous':previous,'router':router})+'\n')
        else: path.write_text(previous+'\n'+router+'\n')
        path.chmod(0o600)
        return path
    def test_no_configuration_preserves_defaults(self):
        self.defaults(BROWSER,'other.desktop');self.manage('retire');self.assertEqual(self.values(),(BROWSER,'other.desktop'))
        self.assertFalse(self.state.parent.exists())
    def test_legacy_json_restore(self):
        path=self.record(BROWSER,ROUTER,True);self.defaults(ROUTER);self.manage('retire');self.assertEqual(self.values(),(BROWSER,BROWSER));self.assertFalse(path.exists());self.manage('retire')
    def test_shell_restore_preserves_tubefish(self):
        self.record(TUBE,SHARED);self.defaults(SHARED);self.manage('retire');self.assertEqual(self.values(),(TUBE,TUBE));self.assertFalse(self.state.exists())
    def test_restore_does_not_override_new_browser_choice(self):
        self.record(BROWSER,ROUTER);self.defaults(ROUTER,'other.desktop');self.manage('retire');self.assertEqual(self.values(),(BROWSER,'other.desktop'))
    def test_partial_failure_keeps_record_and_retry_works(self):
        self.record(BROWSER,ROUTER);self.defaults(ROUTER);self.manage('retire',False,FAIL_SCHEME='https');self.assertEqual(self.values(),(BROWSER,ROUTER));self.assertTrue(self.state.exists());self.manage('retire');self.assertEqual(self.values(),(BROWSER,BROWSER));self.assertFalse(self.state.exists())
    def test_missing_tubefish_falls_back_to_browser(self):
        self.record(TUBE,SHARED);self.defaults(SHARED);(self.apps/TUBE).unlink();self.manage('retire');self.assertEqual(self.values(),(BROWSER,BROWSER))
    def test_refuses_linked_restore_state(self):
        self.state.parent.mkdir(mode=0o700);self.state.symlink_to(self.http);self.defaults(ROUTER);self.manage('retire',False);self.assertEqual(self.values(),(ROUTER,ROUTER))
    def test_refuses_conflicting_restore_state(self):
        self.record(BROWSER,ROUTER);self.record(TUBE,SHARED,True);self.defaults(ROUTER);self.manage('retire',False);self.assertEqual(self.values(),(ROUTER,ROUTER))
    def test_no_record_recovers_obsolete_defaults(self):
        self.defaults(ROUTER);self.manage('retire');self.assertEqual(self.values(),(BROWSER,BROWSER))
    def test_package_needs_no_phone_python(self):
        spec=(ROOT/'rpm/harbour-deejayfish.spec').read_text();self.assertNotIn('Requires: python3',spec)
        self.assertFalse((ROOT/'tools/link-routing.py').exists());self.assertFalse((ROOT/'tools/link-routing.sh').exists())
        subprocess.run(['sh','-n',str(ROOT/'tools/retire-link-chooser.sh')],check=True)
    def test_only_deezer_host_associations(self):
        main=configparser.ConfigParser(interpolation=None);main.read(ROOT/'harbour-deejayfish.desktop')
        types=set(main['Desktop Entry']['MimeType'].strip(';').split(';'))
        self.assertEqual(types,{'x-scheme-handler/deezer','x-url-handler/deezer.com','x-url-handler/www.deezer.com','x-url-handler/link.deezer.com','x-url-handler/deezer.page.link','x-url-handler/dzr.page.link'})
        self.assertEqual(main['Desktop Entry']['Name'],'DeejayFish')
        self.assertEqual(main['X-Sailjail']['Permissions'],'Audio;Internet;WebView')
        self.assertEqual([p.name for p in ROOT.glob('*.desktop')],['harbour-deejayfish.desktop'])
        self.assertFalse(list((ROOT/'packaging').glob('*links.profile')))
    def test_resolution_requires_user_action_and_no_cookies(self):
        src=(ROOT/'src/linkbridge.cpp').read_text();page=(ROOT/'qml/pages/LinkPage.qml').read_text()
        self.assertIn('allowedRedirect(r->url(),location)',src)
        for name in ('CookieLoadControlAttribute','CookieSaveControlAttribute','AuthenticationReuseAttribute'):
            self.assertIn('QNetworkRequest::'+name+',QNetworkRequest::Manual',src)
        self.assertIn('++redirects_<5',src);self.assertIn('deadline_.setInterval(12000)',src)
        self.assertIn('onClicked: page.openLink()',page)
        self.assertIn('onClicked: page.openBrowser()',page)
        self.assertNotIn('Component.onCompleted: page.openLink()',page)
    def test_privacy_only_clears_history(self):
        settings=(ROOT/'qml/pages/SettingsPage.qml').read_text()
        self.assertIn('"Privacy and local data"); glyph: "icon-m-incognito"',settings)
        page=settings.split('active: page.section === "privacy"',1)[1].split('active: page.section === "links"',1)[0]
        self.assertEqual(page.count('ActionRow {'),1);self.assertIn('"Clear local history"',page);self.assertIn('action:"clearHistory"',page);self.assertNotIn('TextSwitch',page)
        for path in ('src/engine.cpp','src/engine.h','src/mpris.h','qml/cover/CoverPage.qml','qml/pages/HomePage.qml'):
            source=(ROOT/path).read_text();self.assertNotIn('hidePlaybackDetails',source);self.assertNotIn('hideHomeActivity',source)

if __name__=='__main__':unittest.main()
