"""Source and geometry regression checks for the 1.0.0 presentation update."""
from pathlib import Path
import re
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


class AppearanceDownloadsTests(unittest.TestCase):
    def test_initial_downloads_header_only_once(self):
        page = (ROOT / 'qml/pages/BrowsePage.qml').read_text()
        self.assertNotIn('downloadsTopTimer', page)
        self.assertNotIn('downloadsTopPending', page)
        self.assertNotIn('list.forceLayout()', page)
        self.assertLess(page.index('id: offlineTabs;'), page.index('id: resultsScope;'))
        self.assertIn('visible: page.searchMode||page.kind==="offline"', page)
        self.assertIn('anchors.top: topPanel.bottom', page)
        self.assertIn('onOfflineChanged: if(page.offlineBrowse) page.refreshOfflineView()', page)
        self.assertIn('property string category: "all"', page)
        self.assertIn('if(libraryCollection || JSON.stringify(rows)!==JSON.stringify(updated))rows=updated', page)

    def test_appearance_preferences_are_bounded_and_device_wide(self):
        source = (ROOT / 'src/engine.cpp').read_text()
        header = (ROOT / 'src/engine.h').read_text()
        settings = (ROOT / 'qml/pages/SettingsPage.qml').read_text()
        for key in ('uiTextSize', 'uiDensity', 'uiIconSize'):
            self.assertIn(f'{key}_=qBound(0,appearance.value("{key}",1).toInt(),2);', source)
            self.assertIn(f'currentIndex: engine.{key}', settings)
            for i in range(3):
                self.assertIn(f'engine.setAppearance("{key}",{i})', settings)
        self.assertIn('QSettings appearance(rootDir_+"/settings.ini",QSettings::IniFormat)', source)
        setter = source.split('void Engine::setAppearance(', 1)[1].split('void Engine::setPurpleAccent', 1)[0]
        self.assertIn('if(!configured_||value<0||value>2)return;', setter)
        self.assertIn('if(!setting||*setting==value)return;', setter)
        self.assertIn('prefs.sync();', setter)
        self.assertLess(setter.index('prefs.status()!=QSettings::NoError'), setter.index('*setting=value'))
        for prop in ('uiTextScale', 'uiDensityScale', 'uiIconScale'):
            self.assertIn(f'Q_PROPERTY(qreal {prop} READ {prop} NOTIFY settingsChanged)', header)
        self.assertIn('Reset size and spacing', settings)

    def test_numbered_album_rows_conserve_title_space(self):
        page = (ROOT / 'qml/pages/BrowsePage.qml').read_text()
        block = page[page.index('id: albumNumber;'):page.index('id: art; visible:')]
        self.assertIn('horizontalAlignment: Text.AlignRight', block)
        self.assertIn('numberMeasure.implicitWidth', block)
        self.assertNotIn('width: Math.max(Theme.itemSizeSmall,implicitWidth)', block)
        self.assertIn('itemDelegate.numberedTrack?numberSpace.implicitWidth', page)
        self.assertIn('itemDelegate.simpleRow?Theme.paddingSmall/2:Theme.paddingSmall', page)
        self.assertIn('id: durationLabel;', page)
        self.assertIn('width: implicitWidth; color: Theme.secondaryColor;', page)
        self.assertIn('trackWords.y+trackTitle.baselineOffset-baselineOffset', block)
        self.assertIn('0.72:uiDensity_==2?1.25:0.90', (ROOT/'src/engine.h').read_text())
        for file in ('ActionRow', 'MiniPlayer', 'LibraryTile'):
            source = (ROOT / f'qml/components/{file}.qml').read_text()
            self.assertIn('Math.max(Theme.itemSizeSmall', source)
            self.assertIn('engine.uiTextScale', source)
            self.assertIn('engine.uiDensityScale', source)

    def test_saved_track_cast_keeps_online_and_signout_boundaries(self):
        source = (ROOT / 'src/engine.cpp').read_text()
        start = source.split('void Engine::startReceiver(', 1)[1].split('void Engine::castState(', 1)[0]
        self.assertNotIn('||offlineMode_||', start)
        for guard in ('!castNetworkAllowed()', '!connected_', '!premium()', '!savedSession()', 'episode_', 'radioActive_', 'preview_'):
            self.assertIn(guard, start)
        go = (ROOT / 'engine-extension/cast_control.go').read_text()
        self.assertIn('c.Login() != nil || c.UserID() != uid || !c.Account().Premium', go)
        self.assertNotIn('curMediaCache()', go)
        self.assertIn('deezer.DownloadTrackContext(ctx, plan, &data)', go)
        signout = source.split('void Engine::forgetSession()', 1)[1].split('void Engine::restartApplication()', 1)[0]
        self.assertIn('revokeOfflineAccess()', signout)
        self.assertNotIn('offline_.clear()', signout)
        castpage = (ROOT / 'qml/pages/CastPage.qml').read_text()
        self.assertIn('consent.checked&&engine.connected&&engine.premium', castpage)
        self.assertNotIn('!engine.offlineMode', castpage)
