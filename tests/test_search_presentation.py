"""Search styling checks; the real Silica viewport remains a device check."""
from source_contract import verify
from pathlib import Path
import re
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
PAGE = ROOT/'qml/pages/BrowsePage.qml'

class SearchPresentationTests(unittest.TestCase):
    def test_categories_and_navigation_preserved(self):
        source = PAGE.read_text()
        header = source[source.index('id: topPanel;'):source.index('    MiniPlayer {')]
        search_header=header.split('Column { width: parent.width; visible: page.fixedCollectionHeader',1)[0]
        self.assertEqual(re.findall(r'\{k:"([^\"]+)",t:"([^\"]+)"\}', search_header),
                         [('all','All'),('track','Songs'),('artist','Artists'),('album','Albums'),('playlist','Playlists')])
        self.assertIn('onClicked: page.chooseCategory(modelData.k)',header)
        self.assertIn('page.queryChanged();',header)
        self.assertIn('EnterKey.onClicked: {searchTimer.stop();page.submitSearch();focus=false}',header)
        self.assertIn('onClicked: {search.focus=false;pageStack.push(Qt.resolvedUrl("RadioPage.qml"),{initialQuery:search.text})}',header)
        self.assertIn('ActionRow {',header)
        self.assertNotIn('Button {',search_header)
        self.assertIn('color: Theme.highlightColor; visible: searchTab.selected',header)
        self.assertIn('visible: page.kind==="search" && !page.loading && !page.errorText && page.rows.length===0',source)
        self.assertIn('visible: page.kind!=="search" && page.receivedInitialResult && !page.loading && !page.errorText && page.rows.length===0',source)

    @unittest.skipUnless(shutil.which('node'), 'Node unavailable')
    def test_tab_geometry(self):
        source=PAGE.read_text()
        row=re.search(r'width: (Math.max\(tabs.width-2\*Theme.horizontalPageMargin,5\*tabs.minimumTabWidth\+4\*spacing\))',source).group(1)
        cell=re.search(r'id: searchTab; width: (.*?); height:',source).group(1)
        minimum=re.search(r'property real minimumTabWidth: (.*)',source).group(1)
        js='''const assert=require('assert');
for(const viewport of [250,320,360,465,720]) for(const textWidth of [55,72,110]) {
  const Theme={horizontalPageMargin:20,paddingSmall:8,itemSizeSmall:48};
  const spacing=Theme.paddingSmall/2, widestTab={implicitWidth:textWidth};
  const tabs={width:viewport}; tabs.minimumTabWidth='''+minimum+''';
  const tabRow={width:'''+row+''',spacing}; const w='''+cell+''';
  assert(w>=Theme.itemSizeSmall && w>=textWidth+2*Theme.paddingSmall);
  assert(Math.abs(w*5+4*spacing-tabRow.width)<0.001);
  const fits=5*tabs.minimumTabWidth+4*spacing<=viewport-2*Theme.horizontalPageMargin;
  assert.strictEqual(tabRow.width+2*Theme.horizontalPageMargin<=viewport,fits);
}
'''
        subprocess.run(['node','-e',js],check=True)

    def test_backend_and_other_ui_unchanged(self):
        verify(self, ("src/", "engine-extension/", "qml/"), ("build.sh", "tools/build-core.sh", "tools/upgrade-go-deps.sh", "harbour-deejayfish.desktop"))
