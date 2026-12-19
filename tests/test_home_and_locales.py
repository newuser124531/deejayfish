"""Home shelf, stable layout and interface-language contracts."""
from pathlib import Path
import subprocess, shutil, unittest, re, json
ROOT=Path(__file__).resolve().parents[1]
class HomeAndLocalesTests(unittest.TestCase):
    def test_home_navigation_and_horizontal_shelves(self):
        home=(ROOT/'qml/pages/HomePage.qml').read_text()
        labels=['title: I18n.t(engine.uiLanguage,"Downloads")','title: I18n.t(engine.uiLanguage,"Podcasts")','title: I18n.t(engine.uiLanguage,"Radio")','heading: I18n.t(engine.uiLanguage,"Saved albums")','heading: I18n.t(engine.uiLanguage,"Saved playlists")','heading: I18n.t(engine.uiLanguage,"Saved artists")','SectionHeading { text: I18n.t(engine.uiLanguage,"Discover")','title: "Flow"','title: I18n.t(engine.uiLanguage,"Discover")','title: I18n.t(engine.uiLanguage,"Charts")','text: I18n.t(engine.uiLanguage,"History")','engine.recent.slice(0,5)','title: I18n.t(engine.uiLanguage,"Settings")']
        positions=[home.index(s) for s in labels];self.assertEqual(positions,sorted(positions))
        shelf=(ROOT/'qml/components/HomeShelf.qml').read_text()
        self.assertIn('orientation: ListView.Horizontal',shelf)
        self.assertIn('maximumLineCount: shelf.titleLines',shelf)
        self.assertIn('cacheBuffer: 0',shelf)
        self.assertEqual(home.count('HomeShelf {'),3)
    def test_locale_catalogue_and_persistence(self):
        source=(ROOT/'qml/components/Locale.js').read_text()
        locales=json.loads(source.split('var languages = ',1)[1].split(';\nvar messages',1)[0])
        messages=json.loads(source.split('var messages = ',1)[1].split(';\nfunction resolve',1)[0])
        expected='en ar eu bn bg ca zh-Hans zh-Hant zh-HK yue hr cs da nl et fi fr gl de el he hi hu id it ja ko lv lt ms nb fa pl pt ro ru sr sk sl es sw sv th tr uk ur vi'.split()
        self.assertEqual([x['code'] for x in locales],expected)
        self.assertEqual(set(messages),set(expected)-{'en'})
        keys=set(messages['pt']);self.assertGreaterEqual(len(keys),219)
        for code,strings in messages.items():
            self.assertTrue({"Songs","Saved artists","Privacy and local data","Clear local history","Open in DeejayFish"}.issubset(strings),code)
            self.assertEqual(set(strings),keys,code)
            self.assertEqual(set(strings),keys,code)
            self.assertTrue(all(isinstance(s,str) and s.strip() for s in strings.values()),code)
        used=set()
        for path in (ROOT/'qml').rglob('*.qml'):
            used.update(re.findall(r'I18n\.t\(engine\.uiLanguage,\s*"([^"\n]+)"\)',path.read_text()))
        self.assertFalse(used-keys,sorted(used-keys))
        cpp=(ROOT/'src/engine.cpp').read_text()
        setter=cpp.split('void Engine::setUiLanguage(',1)[1].split('void Engine::setAppearance',1)[0]
        self.assertEqual(set(re.findall(r'QStringLiteral\("([\w-]+)"\)',setter)),set(expected)|{'system'})
        self.assertIn('QSettings prefs(rootDir_+"/settings.ini"',setter)
        self.assertLess(setter.index('prefs.status()!=QSettings::NoError'),setter.index('uiLanguage_=code'))
    @unittest.skipUnless(shutil.which('node'),'Node optional')
    def test_actual_shelf_and_locale_javascript(self):
        subprocess.run(['node',str(ROOT/'tests/test_home_and_locales.js')],check=True)
    def test_qml_syntax(self):
        linter = shutil.which('qmllint')
        if linter is None:
            self.skipTest('Qt 5 qmllint is unavailable')
        help_text = subprocess.run([linter, '--help'], capture_output=True, text=True)
        if help_text.returncode or '--check-unqualified' not in help_text.stdout:
            self.skipTest('Qt 5 qmllint is unavailable')
        pages = sorted((ROOT / 'qml').rglob('*.qml'))
        subprocess.run([linter, *(str(page) for page in pages)], check=True)
    def test_library_open_does_not_show_sort_hint(self):
        source=(ROOT/'qml/pages/BrowsePage.qml').read_text()
        self.assertNotIn('Using library order where added dates are unavailable',source)
        self.assertNotIn('TopTimer',source)
        self.assertIn('page.receivedInitialResult && !page.loading',source)
        self.assertIn('running: page.loading && page.rows.length===0',source)
