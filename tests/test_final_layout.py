"""Regression contracts for 1.1.2. Silica rendering and timing still need a device."""
from pathlib import Path
import hashlib, shutil, subprocess, unittest
ROOT=Path(__file__).resolve().parents[1]
class FinalLayout(unittest.TestCase):
    def test_stable_collection_header(self):
        s=(ROOT/'qml/pages/BrowsePage.qml').read_text()
        self.assertIn('(libraryCollection || kind==="localArtists") && height>=width',s)
        self.assertLess(s.index('id: collectionFilter;'),s.index('id: resultsScope;'))
        self.assertIn('anchors.top: topPanel.bottom',s)
        self.assertIn('!page.fixedCollectionHeader',s)
        self.assertNotIn('TopTimer',s)
        self.assertIn('localFilterTimer.restart()',s)
    def test_common_shelf_spacing(self):
        h=(ROOT/'qml/pages/HomePage.qml').read_text();d=(ROOT/'qml/pages/DiscoverPage.qml').read_text();s=(ROOT/'qml/components/HomeShelf.qml').read_text()
        self.assertEqual(h.count('HomeShelf {'),3)
        self.assertIn('topGap: Theme.paddingSmall/3; heading:',h)
        self.assertGreaterEqual(d.count('HomeShelf {'),2)
        self.assertIn('SectionHeading {text:I18n.t(engine.uiLanguage,"Explore by genre")',d)
        self.assertIn('titleMetric.implicitHeight',s)
        self.assertIn('height: implicitHeight; verticalAlignment: Text.AlignTop',s)
        self.assertNotIn('childrenRect.height',s)
    def test_numbering_and_podcast_icon(self):
        s=(ROOT/'qml/pages/BrowsePage.qml').read_text()
        self.assertIn('String(itemDelegate.albumPosition)+"."',s)
        self.assertIn('numberSpace.implicitWidth',s)
        self.assertIn('id: episodeBadge; visible: itemDelegate.episodeRow',s)
        self.assertIn('image://theme/icon-m-mic?',s)
    def test_settings_order_and_typography(self):
        s=(ROOT/'qml/pages/SettingsPage.qml').read_text()
        root=s.split('active: page.section === ""',1)[1].split('active: page.section === "appearance"',1)[0]
        labels=['Accounts and profiles','Experience','Appearance','Playback','Downloads','Services and privacy','Privacy and local data','Link handling','Casting','About and tools']
        order=[root.index('"'+label+'"') for label in labels]; self.assertEqual(order,sorted(order))
        self.assertIn('"Experimental"',root)
        self.assertIn('LanguagePage.qml',s.split('active: page.section === "appearance"',1)[1].split('active: page.section === "playback"',1)[0])
        self.assertIn('Theme.fontSizeMedium*engine.uiTextScale',(ROOT/'qml/components/ActionRow.qml').read_text())
    def test_history_controls_are_local_and_guarded(self):
        s=(ROOT/'src/engine.cpp').read_text()
        a=s.split('void Engine::clearLocalHistory',1)[1].split('int Engine::favoriteState',1)[0]
        self.assertIn('!localDataUnlocked_||signingOut_||profileSelecting_',a)
        self.assertIn('!localDataUnlocked_||!historyEnabled_',a)
        self.assertLess(a.index('writeList(dir_+"/recent.json",{})'),a.index('recent_.clear()'))
        self.assertIn('historySuppressedTrack_=idOf(current_)',a)
        self.assertNotIn('SF',a)
    def test_cache_membership_and_versioned_refresh(self):
        s=(ROOT/'src/engine.cpp').read_text();q=(ROOT/'qml/pages/BrowsePage.qml').read_text()
        self.assertIn('if(savedIdsDirty_)',s);self.assertIn('return savedIds_.contains(id);',s)
        self.assertIn('connect(this,&Engine::offlineChanged,this,[this]{savedIdsDirty_=true;});',s)
        lookup=s.split('QString Engine::cacheKey',1)[1].split('void Engine::refreshOffline',1)[0]
        for guard in ('!validID(id)','entries.constFind(key)','!meta.value("Encrypted").toBool()','meta.value("Preview").toBool()','parts[0]!=id||parts[1]!=fmt','!validID(parts[2])||parts[2]==id','!f.isSymLink()','f.size()==size'):
            self.assertIn(guard,lookup)
        self.assertIn('typeof r.libraryVersion==="number"',q)
        self.assertIn('if(acceptLibrary(kind,r))result["libraryVersion"]',s)
        a=(ROOT/'qml/components/Artwork.qml').read_text()
        self.assertIn('onArtworkCached: if(url===art.artworkUrl)',a)
        self.assertNotIn('engine.artworkRevision',a)
    @unittest.skipUnless(shutil.which('node'),'Node unavailable')
    def test_actual_link_parser_and_language_order(self):
        subprocess.run(['node',str(ROOT/'tests/test_final_layout.js')],check=True)
