"""Exercise the retiring shell chooser against isolated native-default fixtures."""
import configparser
import os
from pathlib import Path
import shutil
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
        spec=(ROOT/'rpm/harbour-deejayd.spec').read_text();self.assertNotIn('Requires: python3',spec)
        self.assertFalse((ROOT/'tools/link-routing.py').exists());self.assertFalse((ROOT/'tools/link-routing.sh').exists())
        subprocess.run(['sh','-n',str(ROOT/'tools/retire-link-chooser.sh')],check=True)
    def test_only_deezer_host_associations(self):
        main=configparser.ConfigParser(interpolation=None);main.read(ROOT/'harbour-deejayd.desktop')
        types=set(main['Desktop Entry']['MimeType'].strip(';').split(';'))
        self.assertEqual(types,{'x-scheme-handler/deezer','x-url-handler/deezer.com','x-url-handler/www.deezer.com','x-url-handler/link.deezer.com','x-url-handler/deezer.page.link','x-url-handler/dzr.page.link'})
        self.assertEqual(main['Desktop Entry']['Name'],'Deejay D')
        self.assertEqual(main['X-Sailjail']['Permissions'],'Audio;Internet;RemovableMedia;WebView')
        self.assertEqual([p.name for p in ROOT.glob('*.desktop')],['harbour-deejayd.desktop'])
        self.assertFalse(list((ROOT/'packaging').glob('*links.profile')))
        desktop=main['Desktop Entry']
        self.assertTrue(desktop.getboolean('X-DBusActivatable'))
        service = 'org.opendeezer.sailfish.OpenDeezer'
        self.assertEqual(desktop['X-Maemo-Service'], service)
        self.assertEqual(desktop['X-Maemo-Object-Path'], '/org/opendeezer/sailfish/OpenDeezer')
        self.assertEqual(desktop['X-Maemo-Method'], service + '.openUrl')
        self.assertIn(service, (ROOT/'src/linkbridge.h').read_text())
        self.assertIn(service, (ROOT/'src/linkbridge.cpp').read_text())
        self.assertEqual((ROOT/'packaging/harbour-deejayd.profile').read_text().splitlines()[-1],
                         'dbus-user.talk org.sailfishos.browser.ui')
        self.assertEqual(main['X-Sailjail']['ExecDBus'], '/usr/bin/harbour-deejayd')
        spec = (ROOT/'rpm/harbour-deejayd.spec').read_text()
        posttrans = spec.split('%posttrans\n', 1)[1].split('\n%preun', 1)[0]
        self.assertIn('refresh-link-chooser.sh register', posttrans)
    def test_external_links_open_automatically_without_resolver_cookies(self):
        src=(ROOT/'src/linkbridge.cpp').read_text();page=(ROOT/'qml/pages/LinkPage.qml').read_text()
        self.assertIn('allowedRedirect(reply->url(), location)',src)
        for name in ('CookieLoadControlAttribute','CookieSaveControlAttribute','AuthenticationReuseAttribute'):
            self.assertIn('QNetworkRequest::'+name+', QNetworkRequest::Manual',src)
        self.assertIn('requests_ < MaxShortRequests',src)
        self.assertIn('ResolveTimeoutMs = 12000',src)
        self.assertIn('onClicked: page.openLink()',page)
        self.assertIn('onClicked: page.openBrowser()',page)
        self.assertIn('property bool automaticPending: externalRequest',page)
        self.assertIn('page.openLink()',page)
        self.assertIn('pageStack.replace(target.url, target.properties)',page)
        self.assertIn('String(result.track.id) !== page.trackId',page)
        self.assertIn('Qt.resolvedUrl("TrackActions.qml")',page)
        self.assertNotIn('linkedTrackId',page)
        self.assertNotRegex(page, r'engine\.(play|enqueue)')
    def test_privacy_only_clears_history(self):
        settings=(ROOT/'qml/pages/SettingsPage.qml').read_text()
        self.assertIn('"Privacy and local data"); glyph: "icon-m-incognito"',settings)
        page=settings.split('active: page.section === "privacy"',1)[1].split('active: page.section === "links"',1)[0]
        self.assertEqual(page.count('ActionRow {'),1);self.assertIn('"Clear local history"',page);self.assertIn('action:"clearHistory"',page);self.assertNotIn('TextSwitch',page)
        for path in ('src/engine.cpp','src/engine.h','src/mpris.h','qml/cover/CoverPage.qml','qml/pages/HomePage.qml'):
            source=(ROOT/path).read_text();self.assertNotIn('hidePlaybackDetails',source);self.assertNotIn('hideHomeActivity',source)

class ChooserCacheTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        root = Path(temp.name)
        self.system = root / 'system' / 'applications'
        self.user = root / 'user' / 'applications'
        self.system.mkdir(parents=True)
        self.user.mkdir(parents=True)
        self.desktop = 'harbour-deejayd.desktop'
        self.installed = self.system / self.desktop
        self.installed.write_bytes((ROOT / self.desktop).read_bytes())
        self.key = 'x-url-handler/link.deezer.com'
        (self.system / 'mimeinfo.cache').write_text(
            '[MIME Cache]\n' + self.key + '=' + self.desktop + ';other-native.desktop;\n'
        )
        self.script = (ROOT / 'tools/repair-link-chooser.sh').read_text().replace(
            'system_apps=/usr/share/applications', 'system_apps="$FIXTURE_APPS"'
        )
        if os.getuid() == 0:
            self.script = self.script.replace('[ "$(id -u)" -ne 0 ]', '[ "$(id -u)" -eq 0 ]')
        self.env = dict(os.environ, XDG_DATA_HOME=str(self.user.parent),
                        XDG_DATA_DIRS=str(self.system.parent), FIXTURE_APPS=str(self.system))

    def repair(self, *args):
        subprocess.run(['sh', '-s', '--', *args], input=self.script, text=True, env=self.env,
                       check=True, capture_output=True)

    def test_merges_android_and_native_handlers_without_altering_other_mime_keys(self):
        cache = self.user / 'mimeinfo.cache'
        generic = 'x-scheme-handler/https=harbour-tubefish-links.desktop;'
        cache.write_text('[MIME Cache]\n' + self.key + '=android-deezer.desktop;\n' + generic + '\n')
        defaults = self.user / 'mimeapps.list'
        default_contents = '[Default Applications]\nx-scheme-handler/https=sailfish-browser.desktop;\n'
        defaults.write_text(default_contents)
        self.repair()
        result = cache.read_text()
        self.assertEqual([line for line in result.splitlines() if line.startswith(self.key + '=')], [
            self.key + '=android-deezer.desktop;harbour-deejayd.desktop;other-native.desktop;'
        ])
        self.assertIn(generic, result.splitlines())
        self.assertEqual(defaults.read_text(), default_contents)
        self.assertEqual(list(self.user.glob('*.desktop')), [])
        self.repair()
        self.assertEqual(cache.read_text(), result)

    def test_upgrade_removes_the_obsolete_symlink_and_keeps_the_chooser(self):
        local = self.user / self.desktop
        local.symlink_to(self.installed)
        cache = self.user / 'mimeinfo.cache'
        cache.write_text('[MIME Cache]\n' + self.key + '=android-deezer.desktop;' + self.desktop + ';\n')
        self.repair()
        self.assertEqual(list(self.user.glob('*.desktop')), [])
        self.assertTrue(self.installed.is_file())
        self.assertIn(self.key + '=android-deezer.desktop;' + self.desktop + ';', cache.read_text())

    def test_clean_install_retires_old_deezer_cache_entries_and_symlink(self):
        old = 'harbour-deejayfish.desktop'
        local = self.user / old
        local.symlink_to(self.system / old)
        cache = self.user / 'mimeinfo.cache'
        generic = 'x-scheme-handler/https=harbour-tubefish-links.desktop;'
        cache.write_text('[MIME Cache]\n' + self.key + '=android-deezer.desktop;' + old + ';\n' + generic + '\n')
        with (self.system / 'mimeinfo.cache').open('a') as exported:
            exported.write(self.key + '=' + old + ';\n')
        self.repair()
        result = cache.read_text()
        self.assertFalse(local.is_symlink())
        self.assertNotIn(old, result)
        self.assertIn(self.key + '=android-deezer.desktop;' + self.desktop + ';other-native.desktop;', result)
        self.assertIn(generic, result)
        self.repair()
        self.assertEqual(cache.read_text(), result)

    def test_legacy_user_launcher_is_left_intact(self):
        old = 'harbour-deejayfish.desktop'
        local = self.user / old
        content = '[Desktop Entry]\nName=My Link Handler\n'
        local.write_text(content)
        cache = self.user / 'mimeinfo.cache'
        cache.write_text('[MIME Cache]\n' + self.key + '=' + old + ';\n')
        self.repair()
        self.assertEqual(local.read_text(), content)
        self.assertIn(old + ';', cache.read_text())

    def test_preserves_a_user_supplied_launcher(self):
        local = self.user / self.desktop
        previous = '[Desktop Entry]\nName=DeejayFish\nHidden=true\n'
        local.write_text(previous)
        self.repair()
        self.repair('--remove')
        self.assertFalse(local.is_symlink())
        self.assertEqual(local.read_text(), previous)

    def test_preserves_symlinks_to_a_different_target(self):
        local = self.user / self.desktop
        target = self.user / 'custom.desktop'
        local.symlink_to(target)
        self.repair()
        self.repair('--remove')
        self.assertEqual(local.readlink(), target)

    def test_unregistration_removes_only_deejayfish(self):
        cache = self.user / 'mimeinfo.cache'
        generic = 'x-scheme-handler/https=harbour-tubefish-links.desktop;'
        cache.write_text('[MIME Cache]\n' + self.key + '=android-deezer.desktop;\n' + generic + '\n')
        self.repair()
        (self.user / self.desktop).symlink_to(self.installed)
        self.repair('--remove')
        result = cache.read_text()
        self.assertIn(self.key + '=android-deezer.desktop;other-native.desktop;', result.splitlines())
        self.assertIn(generic, result.splitlines())
        self.assertNotIn(self.desktop, result)
        self.assertFalse((self.user / self.desktop).is_symlink())


class PackagedChooserTests(unittest.TestCase):
    @staticmethod
    def stub(commands, name, body):
        path = commands / name
        path.write_text('#!/bin/sh\n' + body)
        path.chmod(0o755)

    def test_rpm_queues_bounded_systemd_jobs(self):
        spec = (ROOT / 'rpm/harbour-deejayd.spec').read_text()
        worker = '/bin/sh /usr/share/harbour-deejayd/tools/refresh-link-chooser.sh'
        with tempfile.TemporaryDirectory() as temp:
            commands = Path(temp)
            self.stub(commands, 'systemd-run', 'printf "%s\\n" "$*"\n')
            for hook, next_hook, installed, expected in (
                ('posttrans', 'preun', '1', ['--quiet --no-block --service-type=oneshot --property=TimeoutStartSec=30s --property=TimeoutStopSec=3s ' + worker + ' register']),
                ('preun', 'postun', '0', ['--quiet --wait --service-type=oneshot --property=TimeoutStartSec=20s --property=TimeoutStopSec=3s ' + worker + ' unregister']),
                ('postun', 'files', '0', ['--quiet --no-block --service-type=oneshot --property=TimeoutStartSec=10s --property=TimeoutStopSec=3s /usr/bin/update-desktop-database /usr/share/applications']),
                ('preun', 'postun', '1', []),
                ('postun', 'files', '1', []),
            ):
                with self.subTest(hook=hook, installed=installed):
                    body = spec.split('%' + hook + '\n', 1)[1].split('\n%' + next_hook, 1)[0]
                    self.assertNotRegex(body, r'(?:\bwait\s+\$|\bsleep\b|\btrap\b|&\s*$)')
                    body = body.replace('%{_bindir}/systemd-run', str(commands / 'systemd-run'))
                    body = body.replace('%{_bindir}', '/usr/bin').replace('%{_datadir}', '/usr/share').replace('%{name}', 'harbour-deejayd')
                    run = subprocess.run(['/bin/sh', '-e', '-c', body, hook, installed],
                                         check=True, capture_output=True, text=True, timeout=5)
                    self.assertEqual(run.stdout.splitlines(), expected)

    def test_user_session_starts_and_removes_the_packaged_registration(self):
        unit = configparser.ConfigParser()
        unit.read(ROOT / 'packaging/harbour-deejayd-links.service')
        helper = '/bin/sh /usr/share/harbour-deejayd/tools/repair-link-chooser.sh'
        self.assertEqual(unit['Service']['ExecStart'], helper)
        self.assertEqual(unit['Service']['ExecStop'], helper + ' --remove')
        self.assertTrue(unit['Service'].getboolean('RemainAfterExit'))
        self.assertEqual(unit['Unit']['PartOf'], 'user-session.target')
        self.assertEqual(unit['Install']['WantedBy'], 'user-session.target')
        spec = (ROOT / 'rpm/harbour-deejayd.spec').read_text()
        self.assertIn('install -D -m 0644 tools/repair-link-chooser.sh', spec)
        self.assertIn('install -D -m 0644 tools/refresh-link-chooser.sh', spec)
        self.assertIn('ln -s ../%{name}-links.service', spec)

    def test_worker_updates_the_cache_and_the_active_session(self):
        worker = (ROOT / 'tools/refresh-link-chooser.sh').read_text()
        with tempfile.TemporaryDirectory() as temp:
            commands = Path(temp)
            (commands / 'awk').symlink_to(shutil.which('awk'))
            for name, body in {
                'loginctl': '[ "$HAS_SEAT" = 1 ] && printf "c1 100000 defaultuser seat0 tty1\\n"\n',
                'systemctl-user': 'printf "user %s\\n" "$*"\n',
                'update-desktop-database': 'printf "system cache\\n"; exit "$CACHE_STATUS"\n',
            }.items():
                self.stub(commands, name, body)
            script = worker.replace('/usr/bin/', str(commands) + '/')
            for action, seat, status, expected in (
                ('register', '1', 0, ['system cache', 'user daemon-reload', 'user --no-block restart harbour-deejayd-links.service']),
                ('register', '0', 0, ['system cache']),
                ('register', '1', 1, ['system cache', 'user daemon-reload', 'user --no-block restart harbour-deejayd-links.service']),
                ('unregister', '1', 0, ['user stop harbour-deejayd-links.service']),
                ('unregister', '0', 0, []),
            ):
                with self.subTest(action=action, seat=seat, status=status):
                    run = subprocess.run(['/bin/sh', '-c', script, 'worker', action],
                                         env=dict(os.environ, PATH=str(commands), HAS_SEAT=seat, CACHE_STATUS=str(status)),
                                         capture_output=True, text=True, timeout=5)
                    self.assertEqual(run.returncode, status, run.stderr)
                    self.assertEqual(run.stdout.splitlines(), expected)


if __name__=='__main__':unittest.main()
