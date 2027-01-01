"""Current branding, storage identity and settings regression contracts."""
import configparser, subprocess, tempfile, unittest
from pathlib import Path
from source_contract import verify
ROOT=Path(__file__).resolve().parents[1]
class DeejayRelease(unittest.TestCase):
    def test_protected_source_matches_reviewed_baseline(self):
        verify(self, ("src/", "engine-extension/", "tools/", "qml/"), ("build.sh", "harbour-deejayd.desktop", "harbour-deejayd.pro"))
    def test_storage_and_exclusive_package(self):
        d=configparser.ConfigParser();d.read(ROOT/'harbour-deejayd.desktop')
        self.assertEqual(d['X-Sailjail']['OrganizationName'],'org.opendeezer.sailfish')
        self.assertEqual(d['X-Sailjail']['ApplicationName'],'OpenDeezer')
        spec=(ROOT/'rpm/harbour-deejayd.spec').read_text()
        self.assertIn('Conflicts: harbour-opendeezer',spec)
        self.assertIn('Conflicts: harbour-deejayfish',spec)
        self.assertNotIn('Obsoletes:',spec)
        self.assertIn('rootDir_+"/engine.lock"',(ROOT/'src/engine.cpp').read_text())
        source=(ROOT/'src/main.cpp').read_text()
        self.assertIn('setOrganizationName(QStringLiteral("org.opendeezer.sailfish"))',source)
        self.assertIn('setApplicationName(QStringLiteral("OpenDeezer"))',source)
        for name in ('tools/login-mac.sh','tools/LoginMac.swift'):
            self.assertIn('.local/share/org.opendeezer.sailfish/OpenDeezer',(ROOT/name).read_text())
        pre=spec.split('%pre\n',1)[1].split('%prep',1)[0]
        subprocess.run(['sh','-n'],input=pre,text=True,check=True)
        self.assertIn('/usr/bin/harbour-deejayd',pre)
    def test_grouped_settings_routes(self):
        page=(ROOT/'qml/pages/SettingsPage.qml').read_text()
        for section in ('appearance','playback','downloads','profiles','privacy','links','about'):
            self.assertIn('page.openSection("'+section+'")',page)
            self.assertIn('active: page.section === "'+section+'"',page)
        for token in ('setQuality','setBufferMode','setDownloadQuality','setCacheMB','setWifiOnly','setGapless','setAutoUpdatePlaylists','FamilyProfilesPage.qml','{action:"logout"}','{action:"clear"}','CastPage.qml'):
            self.assertIn(token,page)
        self.assertIn('currentIndex: engine.uiPlainBackground',page)
        self.assertIn('engine.uiPlainBackground === 1',(ROOT/'qml/components/DeejayPage.qml').read_text())
        self.assertIn('page.openSection("about")',page)
        self.assertNotIn('cannot be exported through the app',page)
        self.assertIn('LanguagePage.qml',page)
    def test_gallery_and_service_terms(self):
        readme=(ROOT/'README.md').read_text()
        self.assertNotIn('Screenshot pending',readme)
        self.assertIn('docs/SCREENSHOTS.md',readme)
        self.assertIn('cannot be exported through the application',readme)
        self.assertIn('valid paid Deezer subscription',readme)
        self.assertIn('## Development and maintenance',readme)
        self.assertTrue((ROOT/'docs/DEPENDENCIES.md').is_file())
        self.assertTrue((ROOT/'docs/screenshots/home.png').is_file())
        self.assertTrue((ROOT/'docs/screenshots/settings.png').is_file())
    def test_preinstall_refuses_running_clients(self):
        spec=(ROOT/'rpm/harbour-deejayd.spec').read_text()
        pre=spec.split('%pre\n',1)[1].split('%prep',1)[0].replace('/proc/[0-9]*/exe','"$1"/[0-9]*/exe')
        for executable,blocked in [('/usr/bin/harbour-deejayd',True),('/usr/bin/harbour-deejayd (deleted)',True),
                                   ('/usr/bin/harbour-deejayfish',True),('/usr/bin/harbour-deejayfish (deleted)',True),
                                   ('/usr/bin/unrelated',False)]:
            with tempfile.TemporaryDirectory() as tmp:
                p=Path(tmp)/'123';p.mkdir();(p/'exe').symlink_to(executable)
                result=subprocess.run(['sh','-c',pre,'fixture',tmp],capture_output=True)
                self.assertEqual(result.returncode!=0,blocked,executable)
    def test_cover_and_icon_use_same_art(self):
        self.assertEqual((ROOT/'qml/assets/deejayd.png').read_bytes(),(ROOT/'icons/172x172/harbour-deejayd.png').read_bytes())
        self.assertIn('../assets/deejayd.png',(ROOT/'qml/cover/CoverPage.qml').read_text())
