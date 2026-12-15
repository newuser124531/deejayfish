"""Presentation regressions. The Silica runtime and physical screen remain device checks."""
from source_contract import verify
from pathlib import Path
import re
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]

class VisualRefinementTests(unittest.TestCase):
    def test_direct_selectors_and_view_state(self):
        controls = (ROOT/'qml/components/CollectionControls.qml').read_text()
        page = (ROOT/'qml/pages/BrowsePage.qml').read_text()
        self.assertEqual(re.findall(r'onClicked: controls\.sortRequested\((\d)\)', controls), ['0','1','2','3'])
        self.assertIn('Binding { target: sort; property: "currentIndex"; value: controls.sortMode }', controls)
        self.assertEqual(page.count('sortMode: page.sortMode;'), 3)
        self.assertEqual(page.count('onLayoutRequested: engine.setAlbumGrid(grid)'), 2)
        self.assertEqual(page.count('onSortRequested: page.chooseSort(mode)'), 3)
        self.assertIn('visible: page.filterable&&!page.albumSequence', page)
        self.assertIn('if(filterable&&!albumSequence)', page)
        self.assertNotIn('sortMode=(sortMode+1)%4', page)

    @unittest.skipUnless(shutil.which('node'), 'Node unavailable')
    def test_actual_sort_selection_handler(self):
        source = (ROOT/'qml/pages/BrowsePage.qml').read_text()
        handler = next(x.strip() for x in source.splitlines() if 'function chooseSort(mode)' in x)
        js = '''const assert = require('assert');
let sortMode=0, datesLoaded=false, datesToken=-1, dateKind='albums';
let clears=0, rebuilds=0, requests=0;
function stopSelecting(){clears++}
function rebuild(){rebuilds++}
const engine={request(kind,id){assert.strictEqual(kind,'favoriteDates');assert.strictEqual(id,'albums');requests++;return 42}};
''' + handler + '''
chooseSort(3); assert.strictEqual(sortMode,3);assert.strictEqual(requests,0);
chooseSort(1); assert.strictEqual(sortMode,1);assert.strictEqual(requests,1);assert.strictEqual(datesToken,42);
chooseSort(0); assert.strictEqual(sortMode,0);assert.strictEqual(requests,1);
chooseSort(2); assert.strictEqual(sortMode,2);
chooseSort(2);chooseSort(-1);chooseSort(4);assert.strictEqual(sortMode,2);
assert.strictEqual(clears,4);assert.strictEqual(rebuilds,4);
datesToken=-1;datesLoaded=true;chooseSort(1);assert.strictEqual(requests,1);
'''
        subprocess.run(['node','-e',js],check=True)

    def test_preferences_and_confirmation_routes(self):
        settings = (ROOT/'qml/pages/SettingsPage.qml').read_text()
        for index, label in enumerate(('Standard','High quality','Lossless FLAC')):
            self.assertIn(f'MenuItem {{ text: I18n.t(engine.uiLanguage,"{label}"); onClicked: if(engine.quality!=={index})engine.setQuality({index}) }}',settings)
        self.assertNotIn('onCurrentIndexChanged: if(currentIndex>=0 && currentIndex!==engine.quality)',settings)
        self.assertIn('if(n>=256 && n<=32768) engine.setCacheMB(n)',settings)
        for action in ('clear','logout'):
            self.assertIn(f'{{action:"{action}"}}',settings)
        self.assertIn('destructive: true', settings)
        self.assertIn('onClicked: page.cancelAll()', (ROOT/'qml/pages/DownloadQueuePage.qml').read_text())

    def test_theme_metrics_and_accent(self):
        row=(ROOT/'qml/components/ActionRow.qml').read_text()
        mini=(ROOT/'qml/components/MiniPlayer.qml').read_text()
        tile=(ROOT/'qml/components/LibraryTile.qml').read_text()
        self.assertIn('Theme.itemSizeSmall',row)
        self.assertIn('wrapMode: Text.Wrap',row)
        self.assertIn('Theme.errorColor',row)
        self.assertIn('Theme.colorScheme === Theme.LightOnDark',mini)
        self.assertIn('color: mini.surfaceTone',mini)
        self.assertIn('mini.favourite===1?mini.accent:Theme.primaryColor',mini)
        self.assertNotIn('#201c24',mini)
        self.assertIn('tile.featured&&engine.purpleAccent',tile)

    def test_engine_and_dependency_bytes_match_previous_release(self):
        verify(self, ("engine-extension/", "src/", "tools/profile-client", "tools/album-identity"), ("harbour-deejayfish.desktop", "tools/build-core.sh", "tools/upgrade-go-deps.sh", "build.sh"))
